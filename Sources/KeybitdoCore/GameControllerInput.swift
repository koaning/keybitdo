import AppKit
import Foundation
import GameController

/// Reads gamepads recognized by macOS's `GameController` framework (Bluetooth controllers such as
/// 8BitDo in Apple/DualShock 4, Switch, Xbox, or native macOS modes, as well as MFi/DualSense/Xbox
/// controllers over Bluetooth or USB) and translates them into the same `InputEvent` names as `XInputUSB`.
public final class GameControllerInput {
    public typealias EventHandler = (InputEvent, String) -> Void
    public typealias DeviceChangeHandler = (String, Bool) -> Void

    private let onEvent: EventHandler
    private let onRemove: () -> Void
    private let onDeviceChange: DeviceChangeHandler?
    private var attached: [ObjectIdentifier: GCController] = [:]
    private var observers: [NSObjectProtocol] = []

    public init(
        onEvent: @escaping EventHandler,
        onRemove: @escaping () -> Void,
        onDeviceChange: DeviceChangeHandler? = nil
    ) {
        self.onEvent = onEvent
        self.onRemove = onRemove
        self.onDeviceChange = onDeviceChange
    }

    /// Enables background event delivery and starts watching for controller connections.
    public func start() {
        // Without this, macOS stops forwarding controller events whenever the terminal isn't frontmost.
        GCController.shouldMonitorBackgroundEvents = true

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] note in
            guard let controller = note.object as? GCController else { return }
            self?.attach(controller)
        })
        observers.append(center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] note in
            guard let controller = note.object as? GCController else { return }
            self?.detach(controller)
        })
        observers.append(center.addObserver(forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: .main) { [weak self] _ in
            self?.attachConnected()
        })

        attachConnected()
    }

    /// Stops listening and clears handlers on every attached controller.
    public func stop() {
        let center = NotificationCenter.default
        for observer in observers { center.removeObserver(observer) }
        observers.removeAll()
        for controller in attached.values {
            clearHandlers(on: controller)
        }
        attached.removeAll()
    }

    private func attachConnected() {
        for controller in GCController.controllers() {
            attach(controller)
        }
    }

    /// Wires a controller's profile handlers into `onEvent`. Idempotent per controller instance.
    @discardableResult
    func attach(_ controller: GCController, nintendoLayout: Bool? = nil) -> Bool {
        let key = ObjectIdentifier(controller)
        guard attached[key] == nil else { return false }

        controller.handlerQueue = .main
        if controller.playerIndex == .indexUnset {
            controller.playerIndex = .index1
        }

        let useNintendoLayout = nintendoLayout ?? GameControllerInput.isNintendoLayout(
            productCategory: controller.productCategory,
            vendorName: controller.vendorName
        )

        if let gamepad = controller.extendedGamepad {
            wire(gamepad, nintendoLayout: useNintendoLayout)
        } else if let micro = controller.microGamepad {
            wire(micro)
        } else {
            return false
        }

        attached[key] = controller
        let description = GameControllerInput.describe(controller)
        print("connected: \(description)")
        onDeviceChange?(description, true)
        return true
    }

    /// Nintendo Switch controllers report `buttonA`/`buttonB`/`buttonX`/`buttonY` by printed
    /// Nintendo label (A=east, B=south, X=north, Y=west) rather than Xbox/PlayStation position.
    static func isNintendoLayout(productCategory: String, vendorName: String?) -> Bool {
        let combined = "\(productCategory) \(vendorName ?? "")".lowercased()
        return combined.contains("switch") || combined.contains("joy-con") || combined.contains("nintendo")
    }

    func detach(_ controller: GCController) {
        let key = ObjectIdentifier(controller)
        guard attached.removeValue(forKey: key) != nil else { return }
        clearHandlers(on: controller)
        let description = GameControllerInput.describe(controller)
        print("disconnected: \(description)")
        onDeviceChange?(description, false)
        onRemove()
    }

    private func wire(_ gamepad: GCExtendedGamepad, nintendoLayout: Bool) {
        let faceButtons: [(GCControllerButtonInput?, String)] = nintendoLayout
            ? [
                (gamepad.buttonB, "south"),
                (gamepad.buttonA, "east"),
                (gamepad.buttonY, "west"),
                (gamepad.buttonX, "north"),
            ]
            : [
                (gamepad.buttonA, "south"),
                (gamepad.buttonB, "east"),
                (gamepad.buttonX, "west"),
                (gamepad.buttonY, "north"),
            ]

        let buttons: [(GCControllerButtonInput?, String)] = faceButtons + [
            (gamepad.leftShoulder, "lb"),
            (gamepad.rightShoulder, "rb"),
            (gamepad.leftThumbstickButton, "ls"),
            (gamepad.rightThumbstickButton, "rs"),
            (gamepad.buttonMenu, "start"),
            (gamepad.buttonOptions, "select"),
            (gamepad.buttonHome, "home"),
            (gamepad.buttons[GCInputButtonShare], "share"),
        ]
        for (button, name) in buttons {
            button?.pressedChangedHandler = { [weak self] _, _, pressed in
                self?.onEvent(.namedButton(name, pressed), "gc")
            }
        }

        let triggers: [(GCControllerButtonInput, String)] = [
            (gamepad.leftTrigger, "lt"),
            (gamepad.rightTrigger, "rt"),
        ]
        for (trigger, name) in triggers {
            var lastValue: Float?
            trigger.valueChangedHandler = { [weak self] _, value, _ in
                guard lastValue != value else { return }
                lastValue = value
                self?.onEvent(.trigger(name, Double(value)), "gc")
            }
        }

        wireDpad(gamepad.dpad)
        wireStick(gamepad.leftThumbstick, xName: "x", yName: "y")
        wireStick(gamepad.rightThumbstick, xName: "rx", yName: "ry")
    }

    private func wire(_ micro: GCMicroGamepad) {
        let buttons: [(GCControllerButtonInput, String)] = [
            (micro.buttonA, "south"),
            (micro.buttonX, "west"),
            (micro.buttonMenu, "start"),
        ]
        for (button, name) in buttons {
            button.pressedChangedHandler = { [weak self] _, _, pressed in
                self?.onEvent(.namedButton(name, pressed), "gc")
            }
        }
        wireDpad(micro.dpad)
    }

    private func wireDpad(_ dpad: GCControllerDirectionPad) {
        var lastHat: Int?
        var hasEmitted = false
        dpad.valueChangedHandler = { [weak self] pad, _, _ in
            let direction = Mapper.hatDirection(
                up: pad.up.isPressed,
                right: pad.right.isPressed,
                down: pad.down.isPressed,
                left: pad.left.isPressed
            )
            guard !hasEmitted || direction != lastHat else { return }
            hasEmitted = true
            lastHat = direction
            self?.onEvent(.hat(direction), "gc")
        }
    }

    private func wireStick(_ stick: GCControllerDirectionPad, xName: String, yName: String) {
        var lastX: Float = 0
        var lastY: Float = 0
        stick.valueChangedHandler = { [weak self] _, xValue, yValue in
            guard let self else { return }
            if xValue != lastX {
                lastX = xValue
                self.onEvent(.axis(xName, Double(xValue)), "gc")
            }
            if yValue != lastY {
                lastY = yValue
                // GameController uses +Y = up; negate to match HID/XInput convention (+Y = down).
                let inverted = yValue == 0 ? 0.0 : -Double(yValue)
                self.onEvent(.axis(yName, inverted), "gc")
            }
        }
    }

    private func clearHandlers(on controller: GCController) {
        if let gamepad = controller.extendedGamepad {
            let buttons: [GCControllerButtonInput?] = [
                gamepad.buttonA, gamepad.buttonB, gamepad.buttonX, gamepad.buttonY,
                gamepad.leftShoulder, gamepad.rightShoulder,
                gamepad.leftThumbstickButton, gamepad.rightThumbstickButton,
                gamepad.buttonMenu, gamepad.buttonOptions, gamepad.buttonHome,
                gamepad.buttons[GCInputButtonShare],
            ]
            for button in buttons { button?.pressedChangedHandler = nil }
            gamepad.leftTrigger.valueChangedHandler = nil
            gamepad.rightTrigger.valueChangedHandler = nil
            gamepad.dpad.valueChangedHandler = nil
            gamepad.leftThumbstick.valueChangedHandler = nil
            gamepad.rightThumbstick.valueChangedHandler = nil
        }
        if let micro = controller.microGamepad {
            micro.buttonA.pressedChangedHandler = nil
            micro.buttonX.pressedChangedHandler = nil
            micro.buttonMenu.pressedChangedHandler = nil
            micro.dpad.valueChangedHandler = nil
        }
    }

    private static func describe(_ controller: GCController) -> String {
        if let name = controller.vendorName, name != controller.productCategory {
            return "\(name) (\(controller.productCategory))"
        }
        return "\(controller.productCategory) (GameController)"
    }
}
