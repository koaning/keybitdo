# keybitdo

Turn an **8BitDo** gamepad (over **Bluetooth** or **USB**, such as the 8BitDo Pro 2) into a macOS shortcut
pad: each button sends a key or a shortcut such as `cmd+shift+4` or `ctrl+left`. Native Swift, no dependencies
(`GameController`, IOKit `IOHIDManager`, and `IOUSBHost` for input; `CGEvent` for output; SwiftUI for the configurator).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshot-dark.png">
  <img alt="keybitdo macOS configuration UI" src="docs/screenshot-light.png">
</picture>

See [docs/index.html](docs/index.html) for a standalone overview page.

## Ubuntu / Linux (Exact Edition)

A cross-platform [Exact](https://exact.expo.dev/docs/start) version lives in [`exact/`](exact/README.md) so you can run the visual 8BitDo Pro 2 configurator and OS-wide shortcut pad natively on **Ubuntu / Linux** (GTK 4 + kernel `evdev` gamepad input + `/dev/uinput` keyboard output on both Wayland and X11), as well as **macOS** and the **Web** — sharing the exact same `keymap.json` format.

See [exact/README.md](exact/README.md) for Ubuntu setup (`scripts/install-ubuntu-udev.sh`, `exact dev linux`, `exact build linux --release`, and the optional headless `keybitdo-cli`).

## Bluetooth

Pair the controller in **System Settings → Bluetooth**, then start `keybitdo probe` or `keybitdo run`.
You can connect the pad before or after starting `keybitdo`, and it keeps listening while running in the background.

- **Apple / macOS mode (A-mode / DualShock 4), Switch mode (S-mode), Xbox mode (X-mode), or native macOS 8BitDo mode:**
  read through Apple's `GameController` framework. Every button uses the exact same semantic names as wired
  Xbox mode (`south`, `east`, `west`, `north`, `lb`, `rb`, `lt`, `rt`, `ls`, `rs`, `start`, `select`, `home`,
  `hat_*`, `axis_*`), so one `keymap.json` works across both USB and Bluetooth.
- **D-Input / BLE mode:** read through `IOHIDManager` (devices already handled by `GameController` are skipped
  automatically so inputs are never duplicated). Check `probe` for button numbers (`button_N`); Bluetooth
  Simulation triggers map to `lt`/`rt` and Consumer Home/Back buttons map to `home`/`select`.

## Wired USB: why the Pro 2 Wired disconnects on a Mac

Plugged in normally, the pad speaks XInput (the Xbox 360 wired protocol). macOS has no driver for it,
so nothing answers. After about a second the pad falls back to Nintendo Switch Pro Controller mode,
which macOS only supports over Bluetooth, then it gives up and drops off the bus. That is the
"connects, then disconnects" you see in System Information.

`keybitdo` fixes this by claiming the pad from user space the moment it appears, sending the
player-1 LED command a Windows host would send, and reading the XInput reports directly. The pad
then stays connected in Xbox mode for as long as `keybitdo` runs. Start `keybitdo` **before**
plugging the pad in.

Alternative without `keybitdo` running: hold **B** while plugging in the cable. The pad comes up in
DInput mode as a plain HID gamepad, which `keybitdo` also reads (button names differ, see `probe`).

## Setup

1. Build: `swift build` (run the tests with `swift test`).
2. **Configure with the UI** (recommended):
   ```sh
   swift run keybitdo ui
   ```
   - Press any button on your controller (or click it in the diagram) to select it, click **Record Shortcut**, and press the key combo on your keyboard (or type it directly).
   - Use **Open…** (`⌘O`), **Save** (`⌘S`), and **Save As…** (`⇧⌘S`) to load or save JSON keymaps (pass `--config path/to/keymap.json` to open a specific file on launch).
   - Switch between **Configure** (buttons select controls without firing shortcuts) and **Active** (live shortcut output) right from the toolbar.
3. Or use the CLI directly:
   ```sh
   swift run keybitdo probe                      # print raw inputs & virtual names
   swift run keybitdo run --config keymap.json   # run headless with a JSON keymap
   ```
4. **Grant Accessibility.** Enable the terminal app you run it from under System Settings → Privacy & Security → Accessibility (the UI also shows a **Grant Access** button if permission is missing), then restart `keybitdo`.

Add `--any` to either command to match any USB/HID gamepad or joystick, not only 8BitDo devices (VID `0x2DC8`).
Bluetooth controllers recognized by macOS `GameController` are always matched.

**Keep `keybitdo` running.** About a second after nothing polls the pad it switches its report format and
can no longer be read; a restart then prints `is stuck from an earlier session`. Unplug the pad and plug it back
in while `keybitdo` is running. Run only one instance at a time, since two fight over the pad.

## Watching what the pad does

Two terminals give a live view while you plug and unplug:

```sh
swift run keybitdo probe      # terminal 1: claim the pad and print every button, hat and stick change
scripts/usb-watch.sh          # terminal 2: print USB devices appearing (+) and disappearing (-)
```

In terminal 2, `2DC8:3106 "8BitDo Pro 2"` is Xbox mode, which is what you want to see and keep.
`057E:2009 "Pro Controller"` means nothing claimed the pad in time and it fell back to Switch mode;
it will disconnect a second later. Start `probe` first, then plug the pad in.

To keep a timestamped record, e.g. for a bug report:

```sh
swift run keybitdo probe 2>&1 | while IFS= read -r l; do echo "$(date +%T) $l"; done | tee probe.log
```

## Keymap

```json
{ "deadzone": 0.5,
  "map": { "south": "space", "lb": "cmd+tab", "hat_left": "ctrl+left" } }
```

Holding a button holds the shortcut. Ctrl-C or unplugging the pad releases every held key.

**Virtual button names**
- Bluetooth (`GameController`) & wired Xbox mode: `south`, `east`, `west`, `north`, `lb`, `rb`, `ls`, `rs`,
  `start`, `select`, `home`, and the triggers `lt`/`rt`, which count as pressed past `deadzone`.
- DInput mode (Bluetooth D-Input / BLE, or hold B at USB plug-in): `button_N`, the HID button number as shown by `probe`.
- `hat_up`, `hat_down`, `hat_left`, `hat_right`: the d-pad. Diagonals press two.
- `axis_<x|y|rx|ry>_<pos|neg>`: sticks past `deadzone` (0–1), with hysteresis.
  In DInput mode the triggers are axes that rest at -1, so map their `_pos` side (e.g. `axis_rz_pos`).

**Shortcut strings** are case-insensitive keys joined with `+`, using at most one non-modifier key.
- Modifiers: `cmd`/`command`, `shift`, `ctrl`/`control`, `opt`/`option`/`alt`, `fn`.
  A modifier on its own (`"shift"`) holds that modifier.
- Keys: `a`–`z`, `0`–`9`, `space`, `return`/`enter`, `tab`, `esc`/`escape`,
  `delete`/`backspace`, `forwarddelete`, `left`, `right`, `up`, `down`, `home`, `end`,
  `pageup`, `pagedown`, `f1`–`f12`, `minus`, `equal`, `leftbracket`, `rightbracket`,
  `semicolon`, `quote`, `comma`, `period`, `slash`, `backslash`, `grave`.
