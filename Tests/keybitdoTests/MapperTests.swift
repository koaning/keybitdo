@testable import KeybitdoCore
import XCTest

final class MapperTests: XCTestCase {
    func down(_ name: String) -> VirtualEvent { VirtualEvent(name: name, pressed: true) }
    func up(_ name: String) -> VirtualEvent { VirtualEvent(name: name, pressed: false) }

    func testButtonPressAndRelease() {
        let mapper = Mapper()
        XCTAssertEqual(mapper.handle(.button(3, true)), [down("button_3")])
        XCTAssertEqual(mapper.handle(.button(3, true)), [])
        XCTAssertEqual(mapper.handle(.button(3, false)), [up("button_3")])
        XCTAssertEqual(mapper.handle(.button(3, false)), [])
    }

    func testHatDiagonalAndChange() {
        let mapper = Mapper()
        XCTAssertEqual(mapper.handle(.hat(1)), [down("hat_up"), down("hat_right")])
        XCTAssertEqual(mapper.handle(.hat(2)), [up("hat_up")])
        XCTAssertEqual(mapper.handle(.hat(6)), [up("hat_right"), down("hat_left")])
        XCTAssertEqual(mapper.handle(.hat(nil)), [up("hat_left")])
    }

    func testAxisThresholdWithHysteresis() {
        let mapper = Mapper(deadzone: 0.5)
        XCTAssertEqual(mapper.handle(.axis("x", 0.45)), [])
        XCTAssertEqual(mapper.handle(.axis("x", 0.6)), [down("axis_x_pos")])
        XCTAssertEqual(mapper.handle(.axis("x", 0.45)), [])
        XCTAssertEqual(mapper.handle(.axis("x", 0.3)), [up("axis_x_pos")])
        XCTAssertEqual(mapper.handle(.axis("x", -0.9)), [down("axis_x_neg")])
        XCTAssertEqual(mapper.handle(.axis("x", 0.9)), [down("axis_x_pos"), up("axis_x_neg")])
    }

    func testReleaseAll() {
        let mapper = Mapper()
        _ = mapper.handle(.button(1, true))
        _ = mapper.handle(.hat(0))
        XCTAssertEqual(mapper.releaseAll(), [up("button_1"), up("hat_up")])
        XCTAssertEqual(mapper.releaseAll(), [])
        XCTAssertTrue(mapper.pressed.isEmpty)
    }

    func testHIDDecoding() {
        XCTAssertEqual(HIDInput.hatDirection(raw: 0, min: 0, max: 7), 0)
        XCTAssertEqual(HIDInput.hatDirection(raw: 7, min: 0, max: 7), 7)
        XCTAssertNil(HIDInput.hatDirection(raw: 8, min: 0, max: 7))
        XCTAssertEqual(HIDInput.hatDirection(raw: 3, min: 1, max: 8), 2)
        XCTAssertEqual(HIDInput.normalize(raw: 0, min: 0, max: 255), -1)
        XCTAssertEqual(HIDInput.normalize(raw: 255, min: 0, max: 255), 1)
        XCTAssertEqual(HIDInput.normalize(raw: 0, min: -32768, max: 32767), 0, accuracy: 0.001)
    }
}
