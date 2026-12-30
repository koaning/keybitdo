import GameController
@testable import KeybitdoCore
import XCTest

final class GameControllerInputTests: XCTestCase {
    private func drainMainRunLoop() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    func testExtendedGamepadButtonsAndTriggers() {
        var received: [(InputEvent, String)] = []
        let input = GameControllerInput(onEvent: { received.append(($0, $1)) }, onRemove: {})
        let controller = GCController.withExtendedGamepad()
        let gamepad = controller.extendedGamepad!

        XCTAssertTrue(input.attach(controller))
        gamepad.buttonA.setValue(1)
        gamepad.buttonA.setValue(0)
        gamepad.buttonB.setValue(1)
        gamepad.buttonX.setValue(1)
        gamepad.buttonY.setValue(1)
        gamepad.leftShoulder.setValue(1)
        gamepad.rightShoulder.setValue(1)
        gamepad.buttonMenu.setValue(1)
        gamepad.buttonOptions?.setValue(1)
        gamepad.leftThumbstickButton?.setValue(1)
        gamepad.rightThumbstickButton?.setValue(1)
        gamepad.leftTrigger.setValue(0.75)
        gamepad.rightTrigger.setValue(1.0)
        drainMainRunLoop()

        let events = received.map(\.0)
        XCTAssertTrue(received.allSatisfy { $0.1 == "gc" })
        XCTAssertTrue(events.contains(.namedButton("south", true)))
        XCTAssertTrue(events.contains(.namedButton("south", false)))
        XCTAssertTrue(events.contains(.namedButton("east", true)))
        XCTAssertTrue(events.contains(.namedButton("west", true)))
        XCTAssertTrue(events.contains(.namedButton("north", true)))
        XCTAssertTrue(events.contains(.namedButton("lb", true)))
        XCTAssertTrue(events.contains(.namedButton("rb", true)))
        XCTAssertTrue(events.contains(.namedButton("start", true)))
        if gamepad.buttonOptions != nil {
            XCTAssertTrue(events.contains(.namedButton("select", true)))
        }
        if gamepad.leftThumbstickButton != nil {
            XCTAssertTrue(events.contains(.namedButton("ls", true)))
        }
        if gamepad.rightThumbstickButton != nil {
            XCTAssertTrue(events.contains(.namedButton("rs", true)))
        }
        XCTAssertTrue(events.contains(.trigger("lt", 0.75)))
        XCTAssertTrue(events.contains(.trigger("rt", 1.0)))

        input.stop()
    }

    func testExtendedGamepadDpadDeduplicatesDiagonalUpdate() {
        var events: [InputEvent] = []
        let input = GameControllerInput(onEvent: { event, _ in events.append(event) }, onRemove: {})
        let controller = GCController.withExtendedGamepad()
        let gamepad = controller.extendedGamepad!

        input.attach(controller)
        gamepad.dpad.setValueForXAxis(1.0, yAxis: 1.0)
        drainMainRunLoop()
        gamepad.dpad.setValueForXAxis(0.0, yAxis: 0.0)
        drainMainRunLoop()

        XCTAssertEqual(events, [.hat(1), .hat(nil)])
        input.stop()
    }

    func testExtendedGamepadSticksInvertYWithoutNegativeZero() {
        var events: [InputEvent] = []
        let input = GameControllerInput(onEvent: { event, _ in events.append(event) }, onRemove: {})
        let controller = GCController.withExtendedGamepad()
        let gamepad = controller.extendedGamepad!

        input.attach(controller)
        // GameController +Y = up; KeybitdoCore convention is -Y = up (matching HID/XInput).
        gamepad.leftThumbstick.setValueForXAxis(-0.5, yAxis: 1.0)
        drainMainRunLoop()
        gamepad.leftThumbstick.setValueForXAxis(0.0, yAxis: 0.0)
        drainMainRunLoop()
        gamepad.rightThumbstick.setValueForXAxis(0.75, yAxis: -0.5)
        drainMainRunLoop()

        XCTAssertEqual(events, [
            .axis("x", -0.5),
            .axis("y", -1.0),
            .axis("x", 0.0),
            .axis("y", 0.0),
            .axis("rx", 0.75),
            .axis("ry", 0.5),
        ])
        if case let .axis("y", zero) = events[3] {
            XCTAssertEqual(zero.sign, .plus)
        } else {
            XCTFail("expected y axis reset event")
        }
        input.stop()
    }

    func testAttachIdempotentAndDetachClearsHandlers() {
        var events: [InputEvent] = []
        var removedCount = 0
        let input = GameControllerInput(
            onEvent: { event, _ in events.append(event) },
            onRemove: { removedCount += 1 }
        )
        let controller = GCController.withExtendedGamepad()
        let gamepad = controller.extendedGamepad!

        XCTAssertTrue(input.attach(controller))
        XCTAssertFalse(input.attach(controller))

        input.detach(controller)
        XCTAssertEqual(removedCount, 1)

        // Detaching again is a no-op, and subsequent inputs are ignored.
        input.detach(controller)
        XCTAssertEqual(removedCount, 1)
        gamepad.buttonA.setValue(1)
        drainMainRunLoop()
        XCTAssertTrue(events.isEmpty)
    }

    func testNintendoLayoutMapsByPhysicalPosition() {
        XCTAssertTrue(GameControllerInput.isNintendoLayout(productCategory: "Switch Pro Controller", vendorName: "Pro Controller"))
        XCTAssertTrue(GameControllerInput.isNintendoLayout(productCategory: "Joy-Con (L/R)", vendorName: nil))
        XCTAssertFalse(GameControllerInput.isNintendoLayout(productCategory: "DualShock 4", vendorName: "DUALSHOCK 4 Wireless Controller"))
        XCTAssertFalse(GameControllerInput.isNintendoLayout(productCategory: "Xbox One", vendorName: "Xbox Wireless Controller"))

        var events: [InputEvent] = []
        let input = GameControllerInput(onEvent: { event, _ in events.append(event) }, onRemove: {})
        let controller = GCController.withExtendedGamepad()
        let gamepad = controller.extendedGamepad!

        XCTAssertTrue(input.attach(controller, nintendoLayout: true))
        gamepad.buttonB.setValue(1) // Nintendo B = bottom (south)
        gamepad.buttonA.setValue(1) // Nintendo A = right (east)
        gamepad.buttonY.setValue(1) // Nintendo Y = left (west)
        gamepad.buttonX.setValue(1) // Nintendo X = top (north)
        drainMainRunLoop()

        XCTAssertEqual(events, [
            .namedButton("south", true),
            .namedButton("east", true),
            .namedButton("west", true),
            .namedButton("north", true),
        ])
        input.stop()
    }

    func testMicroGamepadFallback() {
        var events: [InputEvent] = []
        let input = GameControllerInput(onEvent: { event, _ in events.append(event) }, onRemove: {})
        let controller = GCController.withMicroGamepad()
        let micro = controller.microGamepad!

        XCTAssertTrue(input.attach(controller))
        micro.buttonA.setValue(1)
        micro.buttonX.setValue(1)
        micro.buttonMenu.setValue(1)
        micro.dpad.setValueForXAxis(-1, yAxis: 0)
        drainMainRunLoop()

        XCTAssertTrue(events.contains(.namedButton("south", true)))
        XCTAssertTrue(events.contains(.namedButton("west", true)))
        XCTAssertTrue(events.contains(.namedButton("start", true)))
        XCTAssertTrue(events.contains(.hat(6)))
        input.stop()
    }
}
