import ApplicationServices
import Foundation
import Carbon.HIToolbox

public enum Modifier: String, CaseIterable {
    case cmd, shift, ctrl, opt, fn

    var keyCode: CGKeyCode {
        switch self {
        case .cmd: return CGKeyCode(kVK_Command)
        case .shift: return CGKeyCode(kVK_Shift)
        case .ctrl: return CGKeyCode(kVK_Control)
        case .opt: return CGKeyCode(kVK_Option)
        case .fn: return CGKeyCode(kVK_Function)
        }
    }

    var flag: CGEventFlags {
        switch self {
        case .cmd: return .maskCommand
        case .shift: return .maskShift
        case .ctrl: return .maskControl
        case .opt: return .maskAlternate
        case .fn: return .maskSecondaryFn
        }
    }

    static let aliases: [String: Modifier] = [
        "cmd": .cmd, "command": .cmd,
        "shift": .shift,
        "ctrl": .ctrl, "control": .ctrl,
        "opt": .opt, "option": .opt, "alt": .opt,
        "fn": .fn,
    ]
}

/// A key plus the modifiers held around it. For a modifier-only shortcut
/// like `shift`, `keyCode` is the modifier's own key and `modifiers` is empty.
public struct Shortcut: Equatable {
    public let keyCode: CGKeyCode
    public let modifiers: [Modifier]
}

public enum ShortcutError: Error, Equatable, CustomStringConvertible {
    case empty
    case unknownKey(String)
    case multipleKeys(String)

    public var description: String {
        switch self {
        case .empty: return "empty shortcut"
        case let .unknownKey(key): return "unknown key '\(key)'"
        case let .multipleKeys(s): return "more than one non-modifier key in '\(s)'"
        }
    }
}

/// Parses strings like `cmd+shift+4`, `ctrl+left` or `space` (case-insensitive).
public func parseShortcut(_ string: String) throws -> Shortcut {
    let parts = string.lowercased().split(separator: "+", omittingEmptySubsequences: false)
        .map { $0.trimmingCharacters(in: .whitespaces) }
    guard !parts.isEmpty, !parts.contains(where: \.isEmpty) else { throw ShortcutError.empty }

    var modifiers: [Modifier] = []
    var key: CGKeyCode?
    for part in parts {
        if let modifier = Modifier.aliases[part] {
            if !modifiers.contains(modifier) { modifiers.append(modifier) }
        } else if let code = keyCodes[part] {
            guard key == nil else { throw ShortcutError.multipleKeys(string) }
            key = code
        } else {
            throw ShortcutError.unknownKey(part)
        }
    }

    if let key { return Shortcut(keyCode: key, modifiers: modifiers) }
    // Modifier-only: the last modifier is the key, the others are held around it.
    let last = modifiers.removeLast()
    return Shortcut(keyCode: last.keyCode, modifiers: modifiers)
}

let keyCodes: [String: CGKeyCode] = {
    let table: [String: Int] = [
        "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E,
        "f": kVK_ANSI_F, "g": kVK_ANSI_G, "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J,
        "k": kVK_ANSI_K, "l": kVK_ANSI_L, "m": kVK_ANSI_M, "n": kVK_ANSI_N, "o": kVK_ANSI_O,
        "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S, "t": kVK_ANSI_T,
        "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X, "y": kVK_ANSI_Y,
        "z": kVK_ANSI_Z,
        "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4,
        "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
        "space": kVK_Space, "return": kVK_Return, "enter": kVK_Return, "tab": kVK_Tab,
        "esc": kVK_Escape, "escape": kVK_Escape,
        "delete": kVK_Delete, "backspace": kVK_Delete, "forwarddelete": kVK_ForwardDelete,
        "left": kVK_LeftArrow, "right": kVK_RightArrow, "up": kVK_UpArrow, "down": kVK_DownArrow,
        "home": kVK_Home, "end": kVK_End, "pageup": kVK_PageUp, "pagedown": kVK_PageDown,
        "f1": kVK_F1, "f2": kVK_F2, "f3": kVK_F3, "f4": kVK_F4, "f5": kVK_F5, "f6": kVK_F6,
        "f7": kVK_F7, "f8": kVK_F8, "f9": kVK_F9, "f10": kVK_F10, "f11": kVK_F11, "f12": kVK_F12,
        "minus": kVK_ANSI_Minus, "equal": kVK_ANSI_Equal,
        "leftbracket": kVK_ANSI_LeftBracket, "rightbracket": kVK_ANSI_RightBracket,
        "semicolon": kVK_ANSI_Semicolon, "quote": kVK_ANSI_Quote, "comma": kVK_ANSI_Comma,
        "period": kVK_ANSI_Period, "slash": kVK_ANSI_Slash, "backslash": kVK_ANSI_Backslash,
        "grave": kVK_ANSI_Grave,
    ]
    return table.mapValues { CGKeyCode($0) }
}()

/// Posts shortcuts as real key events. Requires the Accessibility permission.
public final class KeyPoster {
    private let source = CGEventSource(stateID: .hidSystemState)

    public init() {}

    /// Modifier downs (flags accumulating), then the key down with all flags.
    public func press(_ shortcut: Shortcut) {
        var flags: CGEventFlags = []
        for modifier in shortcut.modifiers {
            flags.insert(modifier.flag)
            post(modifier.keyCode, down: true, flags: flags)
        }
        post(shortcut.keyCode, down: true, flags: flags)
    }

    /// Key up, then modifier ups in reverse order (flags shrinking).
    public func release(_ shortcut: Shortcut) {
        var flags = shortcut.modifiers.reduce(into: CGEventFlags()) { $0.insert($1.flag) }
        post(shortcut.keyCode, down: false, flags: flags)
        for modifier in shortcut.modifiers.reversed() {
            flags.remove(modifier.flag)
            post(modifier.keyCode, down: false, flags: flags)
        }
    }

    private func post(_ key: CGKeyCode, down: Bool, flags: CGEventFlags) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { return }
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }
}

/// Returns whether the process may post events, showing the system prompt if not.
@discardableResult
public func ensureAccessibility() -> Bool {
    let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
    return AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
}
