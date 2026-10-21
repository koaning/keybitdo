# keybitdo — 8BitDo Pro 2 Wired as a macOS shortcut pad

> **Update (2026-10-21):** the pad turned out to be an **8BitDo Pro 2 Wired** (USB `2DC8:3106`), not an
> Ultimate 2C. It comes up in XInput mode, which macOS has no driver for; after ~1 s it falls back to
> Switch Pro Controller mode (`057E:2009`) and then disconnects. `Sources/KeybitdoCore/XInputUSB.swift`
> claims the XInput interface from user space (IOUSBHost) so the pad stays connected. The DInput notes
> below (hold B at plug-in) still work as a fallback. See README.md for the current setup.

## Context
Goal: make an 8BitDo Ultimate 2C wired gamepad work as a configurable macro pad
on macOS: each button sends a key or a shortcut (e.g. `cmd+shift+4`, `ctrl+left`).
The approach below is the native Apple route.

What constrains the design:
- The Ultimate 2C **wired** has only XInput mode (the default) and DInput mode (hold **B** while
  plugging in). It has no Switch or macOS mode. macOS can't read XInput, so the pad must be in DInput mode,
  where it shows up as a generic USB HID game pad.
- Apple's `GameController` framework only recognizes MFi, Xbox, PlayStation and Switch
  controllers, so it probably won't see a generic DInput pad. The native path is
  **IOKit `IOHIDManager`**, which reads any HID device.
- Sending keystrokes to other apps uses **`CGEvent` / `CGEventPost`** and needs the
  Accessibility permission. That rules out the sandboxed Mac App Store; it has to ship as a
  signed app outside the store, which is how Karabiner, BetterTouchTool and others ship.

## Approach: native Swift, Swift Package Manager, no dependencies
Build a single Swift package with an executable `keybitdo` that has two subcommands:
- `keybitdo probe`: opens `IOHIDManager` matching usage page Generic Desktop and usage
  GamePad/Joystick (optionally filtered by 8BitDo vendor ID `0x2DC8`). It prints each
  element change (button number, hat value, axis value) so the user can see which
  physical button is which.
- `keybitdo run [--config keymap.json]`: same input pipeline, but maps events to key events.
  - On button press it sends key-down events for the modifiers, then the key with the flags
    set. On release it sends the key-up events in reverse order, so holding a button holds
    the shortcut.
  - The hat or d-pad maps to 4 virtual buttons (`hat_up`/`down`/`left`/`right`).
  - Sticks and triggers act as virtual buttons past a threshold (`axis_X_pos`/`_neg`,
    `deadzone`), with simple hysteresis to avoid chatter.
  - On startup it calls `AXIsProcessTrustedWithOptions` to show the Accessibility prompt
    if permission is missing.
- Config is JSON, because Swift's `Codable` handles it without dependencies:
  ```json
  { "deadzone": 0.5,
    "map": { "button_1": "space", "button_5": "cmd+tab",
             "hat_left": "ctrl+left", "button_9": "cmd+shift+4" } }
  ```
  A small parser turns strings like `cmd+shift+4` into a virtual key code plus
  `CGEventFlags`.

## Files
- `Package.swift`
- `Sources/keybitdo/main.swift`: argument parsing, run loop
- `Sources/keybitdo/HIDInput.swift`: `IOHIDManager` setup and callbacks that turn HID values into `InputEvent`s
- `Sources/keybitdo/Mapper.swift`: pure logic for virtual buttons, thresholds, and pressed-state tracking
- `Sources/keybitdo/KeyOutput.swift`: shortcut string parser, key code table, `CGEventPost`
- `Tests/keybitdoTests/`: tests for `Mapper` and the shortcut parser (no hardware needed)
- `keymap.example.json`, `README.md` (B+plug-in for DInput, Accessibility setup)

Later, out of scope for now: a menu bar wrapper (`NSStatusItem`) and a LaunchAgent plist
so it starts at login.

## Verification
1. `swift build && swift test` checks the parser and the mapper's state logic.
2. Hold B and plug in the pad, then run `swift run keybitdo probe`. Pressing buttons should print their indices.
3. Run `swift run keybitdo run --config keymap.example.json` and grant Accessibility to the
   terminal. In TextEdit, `space` and arrow mappings should type, `cmd+tab` should switch
   apps, and holding a button should hold the key.

## Sources
- [Manjaro forum: Ultimate 2C wired only works in DInput mode](https://forum.manjaro.org/t/wired-8bitdo-ultimate-2c-only-works-in-dinput-mode/173791)
- [How to Connect an 8BitDo Controller to a Mac](https://www.technobezz.com/how-to-connect-an-8bitdo-controller-to-a-mac)
