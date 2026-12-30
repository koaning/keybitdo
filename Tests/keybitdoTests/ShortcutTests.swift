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

    func testFormatShortcutAndImplicitFnStripping() throws {
        XCTAssertEqual(formatShortcut(keyCode: CGKeyCode(kVK_ANSI_4), modifiers: [.shift, .cmd]), "cmd+shift+4")
        // macOS sets .function automatically for arrow and function keys; strip it so ctrl+left stays ctrl+left.
        XCTAssertEqual(formatShortcut(keyCode: CGKeyCode(kVK_LeftArrow), modifiers: [.ctrl, .fn]), "ctrl+left")
        XCTAssertEqual(formatShortcut(keyCode: CGKeyCode(kVK_F5), modifiers: [.fn]), "f5")
        XCTAssertEqual(formatShortcut(keyCode: CGKeyCode(kVK_Return), modifiers: []), "return")
        XCTAssertEqual(formatModifierOnlyShortcut([.shift]), "shift")
        XCTAssertEqual(formatModifierOnlyShortcut([.shift, .cmd]), "cmd+shift")
        XCTAssertNil(formatModifierOnlyShortcut([]))

        // Round-trip formatted shortcuts back through parseShortcut.
        let formatted = try XCTUnwrap(formatShortcut(keyCode: CGKeyCode(kVK_LeftArrow), modifiers: [.ctrl, .fn]))
        XCTAssertEqual(try parseShortcut(formatted), Shortcut(keyCode: CGKeyCode(kVK_LeftArrow), modifiers: [.ctrl]))
    }

    func testShortcutDisplayLabel() {
        XCTAssertEqual(shortcutDisplayLabel("cmd+shift+4"), "⌘⇧4")
        XCTAssertEqual(shortcutDisplayLabel("ctrl+left"), "⌃←")
        XCTAssertEqual(shortcutDisplayLabel("space"), "Space")
        XCTAssertEqual(shortcutDisplayLabel("return"), "↩")
        XCTAssertEqual(shortcutDisplayLabel("opt+tab"), "⌥⇥")
    }

    func testKeymapConfigSaveAndLoadRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory
        let file = dir.appendingPathComponent("keybitdo-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }

        let original = KeymapConfig(deadzone: 0.4, map: ["south": "space", "east": "return", "hat_left": "ctrl+left"])
        try original.save(to: file.path)
        let loaded = try KeymapConfig.load(from: file.path)
        XCTAssertEqual(loaded, original)
    }

    func testFileWatcherDetectsExternalAtomicSaveAndIgnoresOwnSave() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("keybitdo-watch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let file = dir.appendingPathComponent("keymap.json")
        let initial = KeymapConfig(deadzone: 0.5, map: ["south": "space"])
        let initialData = try initial.save(to: file.path)

        var received: [KeymapConfig] = []
        let expectation = expectation(description: "watcher fires on external atomic edit")
        let watcher = FileWatcher(path: file.path) { data in
            if let decoded = try? JSONDecoder().decode(KeymapConfig.self, from: data) {
                received.append(decoded)
                expectation.fulfill()
            }
        }
        watcher.recordKnownData(initialData)
        watcher.start()
        defer { watcher.stop() }

        // Own save recorded via recordKnownData should NOT trigger a callback.
        let ownEdit = KeymapConfig(deadzone: 0.5, map: ["south": "return"])
        let ownData = try ownEdit.save(to: file.path)
        watcher.recordKnownData(ownData)
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        XCTAssertTrue(received.isEmpty)

        // External atomic edit (as done by Zed / VS Code / etc.) should trigger sync.
        let externalEdit = KeymapConfig(deadzone: 0.35, map: ["rt": "a", "south": "space"])
        try externalEdit.save(to: file.path)
        wait(for: [expectation], timeout: 2.0)
        XCTAssertEqual(received, [externalEdit])
    }
}
