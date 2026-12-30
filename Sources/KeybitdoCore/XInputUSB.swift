import Foundation
import IOKit
import IOUSBHost

/// Decodes the 20-byte Xbox 360 (XInput) input report into `InputEvent`s.
public enum XInputReport {
    static let buttons: [(byte: Int, mask: UInt8, name: String)] = [
        (2, 0x10, "start"), (2, 0x20, "select"), (2, 0x40, "ls"), (2, 0x80, "rs"),
        (3, 0x01, "lb"), (3, 0x02, "rb"), (3, 0x04, "home"),
        (3, 0x10, "south"), (3, 0x20, "east"), (3, 0x40, "west"), (3, 0x80, "north"),
    ]
    /// Stick axes as (offset of little-endian Int16, name, invert). Y is flipped so
    /// that, like HID, positive means down.
    static let axes: [(offset: Int, name: String, invert: Bool)] = [
        (6, "x", false), (8, "y", true), (10, "rx", false), (12, "ry", true),
    ]

    /// Events for the fields that differ from `previous` (all fields when `previous` is nil).
    public static func events(from report: [UInt8], previous: [UInt8]?) -> [InputEvent] {
        guard report.count >= 14, report[0] == 0x00 else { return [] }
        let old = previous.flatMap { $0.count >= 14 ? $0 : nil }
        var events: [InputEvent] = []

        if old == nil || old![2] & 0x0F != report[2] & 0x0F {
            events.append(.hat(hatDirection(report[2])))
        }
        for (byte, mask, name) in buttons where old == nil || old![byte] & mask != report[byte] & mask {
            events.append(.namedButton(name, report[byte] & mask != 0))
        }
        for (byte, name) in [(4, "lt"), (5, "rt")] where old == nil || old![byte] != report[byte] {
            events.append(.trigger(name, Double(report[byte]) / 255))
        }
        for (offset, name, invert) in axes {
            let value = int16(report, offset)
            guard old == nil || int16(old!, offset) != value else { continue }
            let normalized = max(-1, Double(value) / 32767)
            events.append(.axis(name, invert ? -normalized : normalized))
        }
        return events
    }

    /// D-pad bits (up 0x01, down 0x02, left 0x04, right 0x08) as a hat direction.
    static func hatDirection(_ bits: UInt8) -> Int? {
        Mapper.hatDirection(
            up: bits & 0x01 != 0,
            right: bits & 0x08 != 0,
            down: bits & 0x02 != 0,
            left: bits & 0x04 != 0
        )
    }

    private static func int16(_ bytes: [UInt8], _ offset: Int) -> Int16 {
        Int16(bitPattern: UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8)
    }
}

/// Drives pads that come up in Xbox 360 (XInput) mode, such as the 8BitDo Pro 2 Wired.
///
/// macOS has no driver for XInput. Without one, the 8BitDo pads give up after about a second
/// (no interrupt-IN polling) and fall back to Switch mode, then disconnect. This class claims the device from
/// user space as soon as it appears, sends the "player 1" LED command a Windows host
/// would send, and reads the interrupt endpoint.
public final class XInputUSB {
    public typealias EventHandler = (InputEvent, String) -> Void
    public typealias DeviceChangeHandler = (String, Bool) -> Void

    private let vendorID: Int?
    private let onEvent: EventHandler
    private let onRemove: () -> Void
    private let onDeviceChange: DeviceChangeHandler?
    private var port: IONotificationPortRef?
    private var iterator: io_iterator_t = 0
    /// Open device/interface objects, kept alive while the pad is connected.
    private var claimed: [ObjectIdentifier: (device: IOUSBHostDevice, interface: IOUSBHostInterface)] = [:]

    public init(
        vendorID: Int?,
        onEvent: @escaping EventHandler,
        onRemove: @escaping () -> Void,
        onDeviceChange: DeviceChangeHandler? = nil
    ) {
        self.vendorID = vendorID
        self.onEvent = onEvent
        self.onRemove = onRemove
        self.onDeviceChange = onDeviceChange
    }

    /// Watches for XInput devices (USB device class FF/FF/FF) on the current run loop.
    public func start() {
        let port = IONotificationPortCreate(kIOMainPortDefault)
        self.port = port
        CFRunLoopAddSource(CFRunLoopGetCurrent(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .defaultMode)

        // Match every USB device and filter in claim(). IOUSBHostDevice only honours specific key
        // combinations: a dictionary with just idVendor, or just the class triple, matches nothing.
        let matching = IOServiceMatching("IOUSBHostDevice")

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, matching, { context, iterator in
            Unmanaged<XInputUSB>.fromOpaque(context!).takeUnretainedValue().drain(iterator)
        }, context, &iterator)
        drain(iterator)
    }

    /// Releases every claimed pad so the next process (or a rerun) can claim it again.
    /// Without this, a killed process leaves the interface open and later claims fail
    /// with "Unable to send IO" until the pad is replugged.
    public func stop() {
        for (_, pair) in claimed {
            pair.interface.destroy()
            pair.device.destroy()
        }
        claimed.removeAll()
    }

    private func drain(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 {
            claim(service)
        }
    }

    private func claim(_ service: io_service_t) {
        func property(_ key: String) -> Any? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        // XInput pads are vendor-specific at the device level (class FF, subclass FF, protocol FF).
        guard property("bDeviceClass") as? Int == 0xFF, property("bDeviceSubClass") as? Int == 0xFF,
              property("bDeviceProtocol") as? Int == 0xFF else { return }
        if let vendorID, property("idVendor") as? Int != vendorID { return }
        let name = property("USB Product Name") as? String ?? "XInput pad"
        do {
            let device = try IOUSBHostDevice(__ioService: service, options: [], queue: nil, interestHandler: nil)
            // Always (re)configure: it gives fresh interfaces and pipes even if the pad
            // was left half set up, and keeps the kernel from matching drivers to them.
            try device.__configure(withValue: 1, matchInterfaces: false)
            guard let interface = xinputInterface(of: service) else {
                device.destroy()
                return
            }
            let inPipe = try interface.copyPipe(withAddress: 0x81)
            if let outPipe = (try? interface.copyPipe(withAddress: 0x02)) ?? (try? interface.copyPipe(withAddress: 0x01)) {
                // Xbox 360 LED command: 0x06 = player 1 solid.
                var sent = 0
                try? outPipe.__sendIORequest(with: NSMutableData(bytes: [UInt8]([0x01, 0x03, 0x06]), length: 3),
                                             bytesTransferred: &sent, completionTimeout: 0)
            }
            let key = ObjectIdentifier(device)
            claimed[key] = (device, interface)
            let description = "\(name) (Xbox mode)"
            print("connected: \(description)")
            onDeviceChange?(description, true)
            Thread.detachNewThread { [weak self] in self?.read(inPipe, key: key, name: name) }
        } catch {
            print("could not claim \(name): \(error.localizedDescription)")
        }
    }

    /// Finds interface 0 with the XInput signature (class FF, subclass 5D, protocol 01).
    /// Interfaces show up shortly after configuring, so poll briefly. Interfaces from a
    /// previous configuration may still be terminating; opening those fails and is skipped.
    private func xinputInterface(of device: io_service_t) -> IOUSBHostInterface? {
        for _ in 0..<50 {
            var iterator: io_iterator_t = 0
            if IORegistryEntryGetChildIterator(device, kIOServicePlane, &iterator) == KERN_SUCCESS {
                defer { IOObjectRelease(iterator) }
                while case let child = IOIteratorNext(iterator), child != 0 {
                    guard IOObjectConformsTo(child, "IOUSBHostInterface") != 0 else { continue }
                    guard let interface = try? IOUSBHostInterface(__ioService: child, options: [], queue: nil, interestHandler: nil) else { continue }
                    let descriptor = interface.interfaceDescriptor.pointee
                    if descriptor.bInterfaceClass == 0xFF, descriptor.bInterfaceSubClass == 0x5D, descriptor.bInterfaceProtocol == 0x01 {
                        return interface
                    }
                    interface.destroy()
                }
            }
            usleep(10_000)
        }
        return nil
    }

    /// Blocking read loop on a background thread; events are delivered on the main queue.
    private func read(_ pipe: IOUSBHostPipe, key: ObjectIdentifier, name: String) {
        var previous: [UInt8]?
        var failure: Error?
        var received = false
        while true {
            // XInput reports are 20 bytes; 64 leaves room for a pad that changed report format.
            let buffer = NSMutableData(length: 64)!
            var count = 0
            do {
                try pipe.__sendIORequest(with: buffer, bytesTransferred: &count, completionTimeout: 0)
            } catch {
                failure = error
                break
            }
            let report = [UInt8](buffer.prefix(count))
            if !received {
                let hex = report.map { String(format: "%02X", $0) }.joined(separator: " ")
                print("\(name) first report (\(count) bytes): \(hex)")
            }
            received = true
            let events = XInputReport.events(from: report, previous: previous)
            if !events.isEmpty { previous = report }
            DispatchQueue.main.async { events.forEach { self.onEvent($0, "xinput") } }
        }
        DispatchQueue.main.async {
            guard let (device, interface) = self.claimed.removeValue(forKey: key) else { return }
            interface.destroy()
            device.destroy()
            let description = "\(name) (Xbox mode)"
            if received {
                print("disconnected: \(description)" + (failure.map { ": \($0.localizedDescription) (\(ioReturnHex($0)))" } ?? ""))
            } else {
                // The pad flips its report format about a second after nobody polls its
                // interrupt endpoint (e.g. after keybitdo was stopped). Its IN packets then
                // exceed the 32-byte endpoint size (kIOReturnOverrun, then PipeStalled).
                // A USB bus reset does not undo this; only a power cycle does.
                print("\(name) is stuck from an earlier session" + (failure.map { " (\(ioReturnHex($0)))" } ?? "")
                      + ": unplug it and plug it back in while keybitdo keeps running")
            }
            self.onDeviceChange?(description, false)
            self.onRemove()
        }
    }
}

/// IOReturn code of an IOUSBHost error as hex, e.g. 0xE00002E8 (kIOReturnOverrun).
func ioReturnHex(_ error: Error) -> String {
    String(format: "0x%08X", UInt32(bitPattern: Int32(truncatingIfNeeded: (error as NSError).code)))
}
