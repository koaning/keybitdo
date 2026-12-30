import Foundation
import GameController
import IOKit.hid

/// 8BitDo's USB vendor ID.
public let eightBitDoVendorID = 0x2DC8

/// Reads gamepad/joystick HID devices (USB or Bluetooth/BLE) and decodes their element changes into `InputEvent`s.
public final class HIDInput {
    public typealias EventHandler = (InputEvent, String) -> Void
    public typealias DeviceChangeHandler = (String, Bool) -> Void

    private let manager: IOHIDManager
    private let onEvent: EventHandler
    private let onRemove: () -> Void
    private let onDeviceChange: DeviceChangeHandler?
    private let shouldIgnoreDevice: (IOHIDDevice) -> Bool
    /// Cached per-device decision from `shouldIgnoreDevice` (e.g. `GCController.supportsHIDDevice`,
    /// which Apple notes is expensive and should be cached).
    private var ignoredDevices: Set<IOHIDDevice> = []

    private static let genericDesktopPage = kHIDPage_GenericDesktop
    private static let simulationPage = kHIDPage_Simulation
    private static let buttonPage = kHIDPage_Button
    private static let consumerPage = kHIDPage_Consumer
    private static let axisNames: [Int: String] = [
        kHIDUsage_GD_X: "x", kHIDUsage_GD_Y: "y", kHIDUsage_GD_Z: "z",
        kHIDUsage_GD_Rx: "rx", kHIDUsage_GD_Ry: "ry", kHIDUsage_GD_Rz: "rz",
    ]

    /// - Parameters:
    ///   - vendorID: only match devices from this vendor, or any vendor when nil.
    ///   - ignoreGameControllerDevices: skip devices handled by `GameControllerInput` so they don't emit duplicates.
    public init(
        vendorID: Int?,
        ignoreGameControllerDevices: Bool = true,
        onEvent: @escaping EventHandler,
        onRemove: @escaping () -> Void,
        onDeviceChange: DeviceChangeHandler? = nil
    ) {
        self.manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        self.onEvent = onEvent
        self.onRemove = onRemove
        self.onDeviceChange = onDeviceChange
        self.shouldIgnoreDevice = ignoreGameControllerDevices ? { GCController.supportsHIDDevice($0) } : { _ in false }

        let matches = [kHIDUsage_GD_GamePad, kHIDUsage_GD_Joystick].map { usage -> [String: Any] in
            var match: [String: Any] = [
                kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop,
                kIOHIDDeviceUsageKey: usage,
            ]
            if let vendorID { match[kIOHIDVendorIDKey] = vendorID }
            return match
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
    }

    /// Registers callbacks, schedules on the current run loop and opens the manager.
    public func start() throws {
        let context = Unmanaged.passUnretained(self).toOpaque()

        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            guard let context else { return }
            Unmanaged<HIDInput>.fromOpaque(context).takeUnretainedValue().handleMatch(device)
        }, context)

        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            guard let context else { return }
            Unmanaged<HIDInput>.fromOpaque(context).takeUnretainedValue().handleRemove(device)
        }, context)

        IOHIDManagerRegisterInputValueCallback(manager, { context, _, _, value in
            guard let context else { return }
            Unmanaged<HIDInput>.fromOpaque(context).takeUnretainedValue().handle(value)
        }, context)

        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(result),
                          userInfo: [NSLocalizedDescriptionKey: "IOHIDManagerOpen failed (0x\(String(UInt32(bitPattern: result), radix: 16)))"])
        }
    }

    private func handleMatch(_ device: IOHIDDevice) {
        if shouldIgnoreDevice(device) {
            ignoredDevices.insert(device)
            return
        }
        let description = HIDInput.describe(device)
        print("connected: \(description)")
        onDeviceChange?(description, true)
    }

    private func handleRemove(_ device: IOHIDDevice) {
        if ignoredDevices.remove(device) != nil { return }
        let description = HIDInput.describe(device)
        print("disconnected: \(description)")
        onDeviceChange?(description, false)
        onRemove()
    }

    private func handle(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        let device = IOHIDElementGetDevice(element)
        if ignoredDevices.contains(device) { return }

        let page = Int(IOHIDElementGetUsagePage(element))
        let usage = Int(IOHIDElementGetUsage(element))
        let raw = IOHIDValueGetIntegerValue(value)
        let min = IOHIDElementGetLogicalMin(element)
        let max = IOHIDElementGetLogicalMax(element)
        guard let event = HIDInput.decode(page: page, usage: usage, raw: raw, min: min, max: max) else { return }
        let rawDescription = String(format: "page 0x%02X usage 0x%02X value %d", page, usage, raw)
        onEvent(event, rawDescription)
    }

    /// Decodes a single HID element value into an `InputEvent`, or nil if unsupported.
    static func decode(page: Int, usage: Int, raw: Int, min: Int, max: Int) -> InputEvent? {
        if page == buttonPage {
            return .button(usage, raw != 0)
        } else if page == genericDesktopPage, usage == kHIDUsage_GD_Hatswitch {
            return .hat(hatDirection(raw: raw, min: min, max: max))
        } else if page == genericDesktopPage, let name = axisNames[usage] {
            return .axis(name, normalize(raw: raw, min: min, max: max))
        } else if page == simulationPage, usage == kHIDUsage_Sim_Brake {
            return .trigger("lt", normalizeTrigger(raw: raw, min: min, max: max))
        } else if page == simulationPage, usage == kHIDUsage_Sim_Accelerator {
            return .trigger("rt", normalizeTrigger(raw: raw, min: min, max: max))
        } else if page == consumerPage, usage == kHIDUsage_Csmr_ACHome {
            return .namedButton("home", raw != 0)
        } else if page == consumerPage, usage == kHIDUsage_Csmr_ACBack {
            return .namedButton("select", raw != 0)
        }
        return nil
    }

    /// Maps a hat value to 0...7 (clockwise from up); out-of-range means centered.
    static func hatDirection(raw: Int, min: Int, max: Int) -> Int? {
        guard raw >= min, raw <= max, max > min else { return nil }
        let steps = max - min + 1
        return (raw - min) * 8 / steps
    }

    /// Maps a raw value in min...max to -1...1.
    static func normalize(raw: Int, min: Int, max: Int) -> Double {
        guard max > min else { return 0 }
        let fraction = Double(raw - min) / Double(max - min)
        return Swift.min(1, Swift.max(-1, fraction * 2 - 1))
    }

    /// Maps a raw trigger value in min...max to 0...1.
    static func normalizeTrigger(raw: Int, min: Int, max: Int) -> Double {
        guard max > min else { return 0 }
        let fraction = Double(raw - min) / Double(max - min)
        return Swift.min(1, Swift.max(0, fraction))
    }

    private static func describe(_ device: IOHIDDevice) -> String {
        func property(_ key: String) -> Any? { IOHIDDeviceGetProperty(device, key as CFString) }
        let name = property(kIOHIDProductKey) as? String ?? "unknown device"
        let vendor = property(kIOHIDVendorIDKey) as? Int ?? 0
        let product = property(kIOHIDProductIDKey) as? Int ?? 0
        if let transport = property(kIOHIDTransportKey) as? String, !transport.isEmpty {
            return String(format: "%@ (%@, VID 0x%04X, PID 0x%04X)", name, transport, vendor, product)
        }
        return String(format: "%@ (VID 0x%04X, PID 0x%04X)", name, vendor, product)
    }
}
