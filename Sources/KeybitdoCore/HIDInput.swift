import Foundation
import IOKit.hid

/// 8BitDo's USB vendor ID.
public let eightBitDoVendorID = 0x2DC8

/// Reads gamepad/joystick HID devices and decodes their element changes into `InputEvent`s.
public final class HIDInput {
    public typealias EventHandler = (InputEvent, String) -> Void

    private let manager: IOHIDManager
    private let onEvent: EventHandler
    private let onRemove: () -> Void

    private static let genericDesktopPage = kHIDPage_GenericDesktop
    private static let buttonPage = kHIDPage_Button
    private static let axisNames: [Int: String] = [
        kHIDUsage_GD_X: "x", kHIDUsage_GD_Y: "y", kHIDUsage_GD_Z: "z",
        kHIDUsage_GD_Rx: "rx", kHIDUsage_GD_Ry: "ry", kHIDUsage_GD_Rz: "rz",
    ]

    /// - Parameter vendorID: only match devices from this vendor, or any vendor when nil.
    public init(vendorID: Int?, onEvent: @escaping EventHandler, onRemove: @escaping () -> Void) {
        self.manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        self.onEvent = onEvent
        self.onRemove = onRemove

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
            print("connected: \(HIDInput.describe(device))")
        }, context)

        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            print("disconnected: \(HIDInput.describe(device))")
            guard let context else { return }
            Unmanaged<HIDInput>.fromOpaque(context).takeUnretainedValue().onRemove()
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

    private func handle(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        let page = Int(IOHIDElementGetUsagePage(element))
        let usage = Int(IOHIDElementGetUsage(element))
        let raw = IOHIDValueGetIntegerValue(value)
        let min = IOHIDElementGetLogicalMin(element)
        let max = IOHIDElementGetLogicalMax(element)
        let rawDescription = String(format: "page 0x%02X usage 0x%02X value %d", page, usage, raw)

        if page == HIDInput.buttonPage {
            onEvent(.button(usage, raw != 0), rawDescription)
        } else if page == HIDInput.genericDesktopPage, usage == kHIDUsage_GD_Hatswitch {
            onEvent(.hat(HIDInput.hatDirection(raw: raw, min: min, max: max)), rawDescription)
        } else if page == HIDInput.genericDesktopPage, let name = HIDInput.axisNames[usage] {
            onEvent(.axis(name, HIDInput.normalize(raw: raw, min: min, max: max)), rawDescription)
        }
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

    private static func describe(_ device: IOHIDDevice) -> String {
        func property(_ key: String) -> Any? { IOHIDDeviceGetProperty(device, key as CFString) }
        let name = property(kIOHIDProductKey) as? String ?? "unknown device"
        let vendor = property(kIOHIDVendorIDKey) as? Int ?? 0
        let product = property(kIOHIDProductIDKey) as? Int ?? 0
        return String(format: "%@ (VID 0x%04X, PID 0x%04X)", name, vendor, product)
    }
}
