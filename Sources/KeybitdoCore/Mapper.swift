/// A raw input change coming from the gamepad, already decoded from HID.
public enum InputEvent: Equatable {
    /// Button-page usage (1-based) and whether it is down.
    case button(Int, Bool)
    /// A button with a fixed name (e.g. `south`, `start` on Xbox-mode pads) and whether it is down.
    case namedButton(String, Bool)
    /// Hat direction 0...7, clockwise starting at up, or nil when centered.
    case hat(Int?)
    /// Axis name (`x`, `y`, `z`, `rx`, `ry`, `rz`) and value normalized to -1...1.
    case axis(String, Double)
    /// Analog trigger (`lt`, `rt`) with value 0...1; pressed past the deadzone.
    case trigger(String, Double)
}

/// A press or release of a named virtual button, e.g. `button_3`, `hat_left`, `axis_x_pos`.
public struct VirtualEvent: Equatable, CustomStringConvertible {
    public let name: String
    public let pressed: Bool

    public init(name: String, pressed: Bool) {
        self.name = name
        self.pressed = pressed
    }

    public var description: String { "\(name) \(pressed ? "down" : "up")" }
}

/// Turns raw input events into virtual button transitions. Pure logic, no OS calls.
public final class Mapper {
    public var deadzone: Double
    /// Release threshold as a fraction of `deadzone`, so values hovering
    /// around the deadzone don't chatter.
    public let releaseFactor = 0.8
    public private(set) var pressed: Set<String> = []

    public init(deadzone: Double = 0.5) {
        self.deadzone = deadzone
    }

    public func handle(_ event: InputEvent) -> [VirtualEvent] {
        switch event {
        case let .button(index, down):
            return set("button_\(index)", down)

        case let .namedButton(name, down):
            return set(name, down)

        case let .hat(direction):
            let active = Mapper.hatDirections(direction)
            return ["hat_up", "hat_right", "hat_down", "hat_left"].flatMap { set($0, active.contains($0)) }

        case let .axis(name, value):
            let pos = "axis_\(name)_pos"
            let neg = "axis_\(name)_neg"
            return set(pos, crossed(pos, value)) + set(neg, crossed(neg, -value))

        case let .trigger(name, value):
            return set(name, crossed(name, value))
        }
    }

    /// Releases everything currently held, e.g. on disconnect or shutdown.
    public func releaseAll() -> [VirtualEvent] {
        let events = pressed.sorted().map { VirtualEvent(name: $0, pressed: false) }
        pressed.removeAll()
        return events
    }

    /// Converts cardinal d-pad booleans into a hat direction 0...7 (clockwise from up),
    /// or nil when centered or opposing directions are held.
    public static func hatDirection(up: Bool, right: Bool, down: Bool, left: Bool) -> Int? {
        switch (up, right, down, left) {
        case (true, false, false, false): return 0
        case (true, true, false, false): return 1
        case (false, true, false, false): return 2
        case (false, true, true, false): return 3
        case (false, false, true, false): return 4
        case (false, false, true, true): return 5
        case (false, false, false, true): return 6
        case (true, false, false, true): return 7
        default: return nil
        }
    }

    /// Directions active for a hat value; diagonals activate two.
    static func hatDirections(_ direction: Int?) -> Set<String> {
        switch direction {
        case 0: return ["hat_up"]
        case 1: return ["hat_up", "hat_right"]
        case 2: return ["hat_right"]
        case 3: return ["hat_down", "hat_right"]
        case 4: return ["hat_down"]
        case 5: return ["hat_down", "hat_left"]
        case 6: return ["hat_left"]
        case 7: return ["hat_up", "hat_left"]
        default: return []
        }
    }

    /// Threshold with hysteresis: press above `deadzone`, release below `deadzone * releaseFactor`.
    private func crossed(_ name: String, _ value: Double) -> Bool {
        pressed.contains(name) ? value >= deadzone * releaseFactor : value > deadzone
    }

    private func set(_ name: String, _ down: Bool) -> [VirtualEvent] {
        guard down != pressed.contains(name) else { return [] }
        if down { pressed.insert(name) } else { pressed.remove(name) }
        return [VirtualEvent(name: name, pressed: down)]
    }
}
