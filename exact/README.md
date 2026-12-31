# keybitdo (Exact — Ubuntu / Linux, macOS & Web)

Cross-platform [Exact](https://exact.expo.dev/docs/start) edition of **keybitdo** so the same 8BitDo Pro 2 configurator and shortcut engine runs natively on **Ubuntu / Linux** (GTK 4 + Wayland/X11), **macOS**, and the **Web**.

It reads and writes the exact same `keymap.json` schema (`deadzone` + `map`) as the native Swift macOS app at the repository root.

## How it works on Ubuntu / Linux

- **UI (`app.contract` + `app.forma`)**: Native GTK 4 window built with Exact (`exact dev linux` / `exact build linux --release` `.deb`).
- **Gamepad input (`crates/keybitdo_engine/src/linux_backend.rs`)**: Pure-Rust Linux `evdev` scanner (`/dev/input/event*`) with zero C library dependencies beyond `libc`. Supports 8BitDo Pro 2 over USB (X-Input / D-Input) and Bluetooth (X-Input, Switch Pro, DualShock / Apple, D-Input), hot-plugging, and analog stick/trigger hysteresis.
- **Shortcut output (`/dev/uinput`)**: Creates a kernel-level virtual keyboard (`keybitdo virtual keyboard`) via `/dev/uinput`, so mapped shortcuts (`cmd`/`super`, `ctrl`, `alt`/`opt`, `shift`, keys, arrows, function keys) work natively on **both Wayland (GNOME/Mutter, KDE, Sway) and X11** without `xdotool` or `ydotool`.

## Ubuntu 24.04+ Setup

### 1. Grant `/dev/uinput` and controller permissions (once)

Run the included udev helper from the repository root so `keybitdo` can read controllers and emit shortcuts without `sudo`:

```sh
./scripts/install-ubuntu-udev.sh
```

Log out and back in once (or replug your 8BitDo pad) so the `input` group and `uaccess` rule take effect.

### 2. Install Exact and Linux presenters

Install GTK 4 development files, Rust (`rustup`), and Bun, then install `exact` and the Linux desktop presenters (following [exact.expo.dev/docs/platforms/linux](https://exact.expo.dev/docs/platforms/linux)):

```sh
sudo apt update
sudo apt install -y build-essential pkg-config libgtk-4-dev

git clone https://github.com/expo/exact.git ~/exact
cd ~/exact
bun install --frozen-lockfile
cargo install --locked --path cli
cargo install --locked --profile linux --path host/linux \
  --features local,sends,commands,script-http,wayland-desktop --bins
exact setup
```

### 3. Run or package on Ubuntu

From this `exact/` directory:

```sh
# Live development window (GTK 4)
exact dev linux

# Build standalone Linux binary
exact build linux

# Build a Debian/Ubuntu .deb package
exact build linux --release
```

### Optional: Headless Linux CLI (`probe` / `run`)

If you also want to run keybitdo headless from a terminal on Ubuntu (like `swift run keybitdo probe` / `run` on macOS):

```sh
# Inspect raw/virtual inputs from your controller
cargo run --manifest-path crates/keybitdo_cli/Cargo.toml -- probe

# Run headless with your keymap.json
cargo run --manifest-path crates/keybitdo_cli/Cargo.toml -- run --config ../keymap.example.json
```

Add `--any` to match any USB/Bluetooth gamepad, not just 8BitDo / Bluetooth controllers.

## Running on macOS & Web

```sh
# Static web preview (reads real controllers via the browser Gamepad API)
exact dev web

# Native macOS Exact app
exact dev macos
```

## Checking & Testing

```sh
# Contract checks for every target
exact check linux
exact check macos
exact check web

# Contract UI tests + autonomous verification
exact test
exact verify

# Rust engine unit tests (and Linux x86_64 cross-check from macOS)
cargo test --manifest-path crates/keybitdo_engine/Cargo.toml
cargo check --manifest-path crates/keybitdo_engine/Cargo.toml --target x86_64-unknown-linux-gnu
```

## Files

- `app.contract` — Interactive 8BitDo Pro 2 diagram, shortcut recorder, live validator, deadzone slider, mappings list, and Open/Save dialog
- `app.forma` — Light (G Classic) and dark (Black Edition) design tokens
- `app.json` — Exact app manifest (`dev.keybitdo.app`)
- `app.test.contract` — Hostless Contract tests
- `modules/controller/module.contract` — Native module interface (`events` stream + file/mode/config operations)
- `modules/controller/rust/` — Native Rust provider used on Linux and macOS
- `modules/controller/web/index.mjs` — Browser Gamepad API + `localStorage` provider for Web
- `crates/keybitdo_engine/` — Shared pure-Rust mapper, shortcut parser, JSON config, Linux `evdev`+`uinput` backend, and macOS `GameController`+`CGEvent` backend
- `crates/keybitdo_cli/` — Optional headless `probe` / `run` CLI binary
