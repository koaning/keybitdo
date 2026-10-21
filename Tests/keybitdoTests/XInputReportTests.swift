@testable import KeybitdoCore
import XCTest

final class XInputReportTests: XCTestCase {
    func report(_ patch: [Int: UInt8] = [:]) -> [UInt8] {
        var bytes: [UInt8] = [0x00, 0x14] + [UInt8](repeating: 0, count: 18)
        for (index, value) in patch { bytes[index] = value }
        return bytes
    }

    func testFirstReportEmitsEverything() {
        let events = XInputReport.events(from: report(), previous: nil)
        XCTAssertEqual(events.first, .hat(nil))
        XCTAssertTrue(events.contains(.namedButton("south", false)))
        XCTAssertTrue(events.contains(.trigger("lt", 0)))
        XCTAssertTrue(events.contains(.axis("x", 0)))
    }

    func testOnlyChangesAreEmitted() {
        // Captured from the 8BitDo Pro 2 Wired: face button bit 0x10 in byte 3.
        XCTAssertEqual(XInputReport.events(from: report([3: 0x10]), previous: report()), [.namedButton("south", true)])
        XCTAssertEqual(XInputReport.events(from: report([3: 0x30]), previous: report([3: 0x10])), [.namedButton("east", true)])
        XCTAssertEqual(XInputReport.events(from: report(), previous: report()), [])
    }

    func testDpadTriggersAndSticks() {
        XCTAssertEqual(XInputReport.events(from: report([2: 0x09]), previous: report()), [.hat(1)]) // up + right
        XCTAssertEqual(XInputReport.events(from: report([5: 0xFF]), previous: report()), [.trigger("rt", 1)])
        // Left stick fully up: Y = +32767 in XInput, reported as -1 (HID convention, down is positive).
        XCTAssertEqual(XInputReport.events(from: report([8: 0xFF, 9: 0x7F]), previous: report()), [.axis("y", -1)])
        XCTAssertEqual(XInputReport.events(from: report([6: 0x00, 7: 0x80]), previous: report()), [.axis("x", -1)])
    }

    func testIgnoresNonInputReports() {
        XCTAssertEqual(XInputReport.events(from: [0x01, 0x03, 0x06], previous: nil), [])
    }

    func testMapperTriggerHysteresis() {
        let mapper = Mapper(deadzone: 0.5)
        XCTAssertEqual(mapper.handle(.trigger("rt", 0.9)), [VirtualEvent(name: "rt", pressed: true)])
        XCTAssertEqual(mapper.handle(.trigger("rt", 0.45)), [])
        XCTAssertEqual(mapper.handle(.trigger("rt", 0.1)), [VirtualEvent(name: "rt", pressed: false)])
        XCTAssertEqual(mapper.handle(.namedButton("start", true)), [VirtualEvent(name: "start", pressed: true)])
    }
}
