import Carbon.HIToolbox
@testable import KeybitdoCore
import XCTest

final class ShortcutTests: XCTestCase {
    func testModifiersAndKey() throws {
        XCTAssertEqual(try parseShortcut("cmd+shift+4"),
                       Shortcut(keyCode: CGKeyCode(kVK_ANSI_4), modifiers: [.cmd, .shift]))
        XCTAssertEqual(try parseShortcut("ctrl+left"),
                       Shortcut(keyCode: CGKeyCode(kVK_LeftArrow), modifiers: [.ctrl]))
    }

    func testPlainKey() throws {
        XCTAssertEqual(try parseShortcut("space"), Shortcut(keyCode: CGKeyCode(kVK_Space), modifiers: []))
    }

    func testCaseInsensitiveAndAliases() throws {
        XCTAssertEqual(try parseShortcut("CMD+Tab"), Shortcut(keyCode: CGKeyCode(kVK_Tab), modifiers: [.cmd]))
        XCTAssertEqual(try parseShortcut("alt+a"), Shortcut(keyCode: CGKeyCode(kVK_ANSI_A), modifiers: [.opt]))
        XCTAssertEqual(try parseShortcut("command + option + escape"),
                       Shortcut(keyCode: CGKeyCode(kVK_Escape), modifiers: [.cmd, .opt]))
    }

    func testModifierOnly() throws {
        XCTAssertEqual(try parseShortcut("shift"), Shortcut(keyCode: CGKeyCode(kVK_Shift), modifiers: []))
        XCTAssertEqual(try parseShortcut("cmd+shift"), Shortcut(keyCode: CGKeyCode(kVK_Shift), modifiers: [.cmd]))
    }

    func testErrors() {
        XCTAssertThrowsError(try parseShortcut("cmd+banana")) { XCTAssertEqual($0 as? ShortcutError, .unknownKey("banana")) }
        XCTAssertThrowsError(try parseShortcut("")) { XCTAssertEqual($0 as? ShortcutError, .empty) }
        XCTAssertThrowsError(try parseShortcut("cmd+")) { XCTAssertEqual($0 as? ShortcutError, .empty) }
        XCTAssertThrowsError(try parseShortcut("a+b")) { XCTAssertEqual($0 as? ShortcutError, .multipleKeys("a+b")) }
    }
}
