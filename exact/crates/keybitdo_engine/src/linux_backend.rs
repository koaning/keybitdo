#![cfg(target_os = "linux")]

use crate::mapper::{DpadState, InputEvent};
use crate::shortcut::{all_linux_key_codes, Shortcut};
use evdev::{
    uinput::VirtualDeviceBuilder, AbsoluteAxisType, AttributeSet, Device, EventType,
    InputEvent as EvInputEvent, InputEventKind, Key,
};
use std::collections::{HashMap, HashSet};
use std::fs::OpenOptions;
use std::os::unix::io::AsRawFd;
use std::path::PathBuf;
use std::sync::{
    atomic::{AtomicBool, Ordering},
    Arc, Mutex,
};
use std::thread;
use std::time::Duration;

pub const EIGHTBITDO_VENDOR_ID: u16 = 0x2DC8;

/// Permission diagnostics for Ubuntu/Linux (`/dev/uinput` for key injection, `/dev/input` for gamepads).
#[derive(Debug, Clone)]
pub struct LinuxPermissions {
    pub uinput_writable: bool,
    pub input_readable: bool,
    pub detail: String,
}

pub fn check_permissions() -> LinuxPermissions {
    let uinput_writable = OpenOptions::new().write(true).open("/dev/uinput").is_ok();
    let input_readable = std::fs::read_dir("/dev/input")
        .ok()
        .map(|entries| {
            entries.flatten().any(|e| {
                e.file_name()
                    .to_str()
                    .map(|n| n.starts_with("event"))
                    .unwrap_or(false)
                    && OpenOptions::new().read(true).open(e.path()).is_ok()
            })
        })
        .unwrap_or(false);

    let detail = if uinput_writable && input_readable {
        "Linux evdev + uinput ready".to_string()
    } else if !uinput_writable {
        "Cannot open /dev/uinput. Run scripts/install-ubuntu-udev.sh (or add yourself to the input group and uinput udev rule) so Active mode can send shortcuts on Wayland & X11."
            .to_string()
    } else {
        "Cannot read /dev/input/event*. Add your user to the input group: sudo usermod -aG input $USER, then log out and back in."
            .to_string()
    };

    LinuxPermissions {
        uinput_writable,
        input_readable,
        detail,
    }
}

/// Injects keyboard shortcuts via Linux `/dev/uinput`.
/// Because uinput emits real kernel keyboard events, shortcuts work natively on both Wayland and X11.
pub struct LinuxKeyPoster {
    device: Mutex<Option<evdev::uinput::VirtualDevice>>,
}

impl Default for LinuxKeyPoster {
    fn default() -> Self {
        Self::new()
    }
}

impl LinuxKeyPoster {
    pub fn new() -> Self {
        Self {
            device: Mutex::new(Self::try_open_uinput().ok()),
        }
    }

    fn try_open_uinput() -> Result<evdev::uinput::VirtualDevice, String> {
        let mut keys = AttributeSet::<Key>::new();
        for code in all_linux_key_codes() {
            keys.insert(Key::new(code));
        }
        VirtualDeviceBuilder::new()
            .map_err(|e| format!("uinput open failed: {e}"))?
            .name("keybitdo virtual keyboard")
            .with_keys(&keys)
            .map_err(|e| format!("uinput with_keys failed: {e}"))?
            .build()
            .map_err(|e| format!("uinput build failed: {e}"))
    }

    pub fn is_ready(&self) -> bool {
        let mut guard = self.device.lock().unwrap();
        if guard.is_none() {
            if let Ok(dev) = Self::try_open_uinput() {
                *guard = Some(dev);
            }
        }
        guard.is_some()
    }

    pub fn press(&self, shortcut: &Shortcut) {
        let mut guard = self.device.lock().unwrap();
        if guard.is_none() {
            *guard = Self::try_open_uinput().ok();
        }
        let Some(dev) = guard.as_mut() else { return };
        let mut events = Vec::with_capacity(shortcut.modifiers.len() + 1);
        for modifier in &shortcut.modifiers {
            events.push(EvInputEvent::new(
                EventType::KEY,
                modifier.linux_key_code(),
                1,
            ));
        }
        events.push(EvInputEvent::new(
            EventType::KEY,
            shortcut.primary.linux_key_code(),
            1,
        ));
        let _ = dev.emit(&events);
    }

    pub fn release(&self, shortcut: &Shortcut) {
        let mut guard = self.device.lock().unwrap();
        let Some(dev) = guard.as_mut() else { return };
        let mut events = Vec::with_capacity(shortcut.modifiers.len() + 1);
        events.push(EvInputEvent::new(
            EventType::KEY,
            shortcut.primary.linux_key_code(),
            0,
        ));
        for modifier in shortcut.modifiers.iter().rev() {
            events.push(EvInputEvent::new(
                EventType::KEY,
                modifier.linux_key_code(),
                0,
            ));
        }
        let _ = dev.emit(&events);
    }
}

struct OpenGamepad {
    path: PathBuf,
    name: String,
    device: Device,
    abs_ranges: HashMap<u16, (i32, i32)>,
    has_rx_ry: bool,
    xbox_xy_swap: bool,
    dpad: DpadState,
}

impl OpenGamepad {
    fn open(path: PathBuf, match_any: bool) -> Option<Self> {
        let device = Device::open(&path).ok()?;
        let name = device.name().unwrap_or("Gamepad").to_string();
        // Never open our own virtual keyboard!
        if name == "keybitdo virtual keyboard" {
            return None;
        }
        if !is_gamepad(&device) {
            return None;
        }
        let id = device.input_id();
        if !match_any && !is_supported_8bitdo_or_bluetooth(&name, id.vendor(), id.bus_type().0) {
            return None;
        }

        // Switch to non-blocking mode so one poll loop handles multiple hot-plugged controllers cleanly.
        let fd = device.as_raw_fd();
        unsafe {
            let flags = libc::fcntl(fd, libc::F_GETFL);
            if flags >= 0 {
                libc::fcntl(fd, libc::F_SETFL, flags | libc::O_NONBLOCK);
            }
        }

        let mut abs_ranges = HashMap::new();
        if let Ok(state) = device.get_abs_state() {
            for (idx, info) in state.iter().enumerate() {
                if info.maximum > info.minimum {
                    abs_ranges.insert(idx as u16, (info.minimum, info.maximum));
                }
            }
        }

        let has_rx_ry = abs_ranges.contains_key(&AbsoluteAxisType::ABS_RX.0)
            && abs_ranges.contains_key(&AbsoluteAxisType::ABS_RY.0);

        // In Linux kernel `xpad`, Xbox controllers emit BTN_X (0x133 / BTN_NORTH) for the physical West button
        // and BTN_Y (0x134 / BTN_WEST) for the physical North button. Switch Pro / DualShock / HID follow BTN_NORTH=top.
        let lower_name = name.to_lowercase();
        let xbox_xy_swap = id.vendor() == 0x045E
            || lower_name.contains("xbox")
            || lower_name.contains("x-box")
            || (id.vendor() == EIGHTBITDO_VENDOR_ID
                && matches!(id.product(), 0x3105 | 0x3106 | 0x3010 | 0x3100));

        Some(Self {
            path,
            name,
            device,
            abs_ranges,
            has_rx_ry,
            xbox_xy_swap,
            dpad: DpadState::default(),
        })
    }

    fn normalize_stick(&self, axis: AbsoluteAxisType, raw: i32) -> f64 {
        let Some(&(min_i, max_i)) = self.abs_ranges.get(&axis.0) else {
            return (raw as f64 / 32767.0).clamp(-1.0, 1.0);
        };
        let min = min_i as f64;
        let max = max_i as f64;
        let span = max - min;
        if span <= 0.0 {
            return 0.0;
        }
        let norm = ((raw as f64 - min) / span) * 2.0 - 1.0;
        norm.clamp(-1.0, 1.0)
    }

    fn normalize_trigger(&self, axis: AbsoluteAxisType, raw: i32) -> f64 {
        let Some(&(min_i, max_i)) = self.abs_ranges.get(&axis.0) else {
            return (raw as f64 / 255.0).clamp(0.0, 1.0);
        };
        let min = min_i as f64;
        let max = max_i as f64;
        let span = max - min;
        if span <= 0.0 {
            return 0.0;
        }
        ((raw as f64 - min) / span).clamp(0.0, 1.0)
    }

    fn translate_event(&mut self, ev: EvInputEvent) -> Option<InputEvent> {
        match ev.kind() {
            InputEventKind::Key(key) => {
                let down = ev.value() != 0;
                match key {
                    Key::BTN_SOUTH => Some(InputEvent::NamedButton("south".into(), down)),
                    Key::BTN_EAST => Some(InputEvent::NamedButton("east".into(), down)),
                    Key::BTN_NORTH => {
                        let name = if self.xbox_xy_swap { "west" } else { "north" };
                        Some(InputEvent::NamedButton(name.into(), down))
                    }
                    Key::BTN_WEST => {
                        let name = if self.xbox_xy_swap { "north" } else { "west" };
                        Some(InputEvent::NamedButton(name.into(), down))
                    }
                    Key::BTN_TL => Some(InputEvent::NamedButton("lb".into(), down)),
                    Key::BTN_TR => Some(InputEvent::NamedButton("rb".into(), down)),
                    Key::BTN_TL2 => Some(InputEvent::NamedButton("lt".into(), down)),
                    Key::BTN_TR2 => Some(InputEvent::NamedButton("rt".into(), down)),
                    Key::BTN_SELECT => Some(InputEvent::NamedButton("select".into(), down)),
                    Key::BTN_START => Some(InputEvent::NamedButton("start".into(), down)),
                    Key::BTN_MODE => Some(InputEvent::NamedButton("home".into(), down)),
                    Key::BTN_THUMBL => Some(InputEvent::NamedButton("ls".into(), down)),
                    Key::BTN_THUMBR => Some(InputEvent::NamedButton("rs".into(), down)),
                    Key::KEY_RECORD | Key::BTN_Z | Key::BTN_C => {
                        Some(InputEvent::NamedButton("share".into(), down))
                    }
                    Key::BTN_DPAD_UP => {
                        self.dpad.up = down;
                        Some(InputEvent::Hat(self.dpad.direction()))
                    }
                    Key::BTN_DPAD_DOWN => {
                        self.dpad.down = down;
                        Some(InputEvent::Hat(self.dpad.direction()))
                    }
                    Key::BTN_DPAD_LEFT => {
                        self.dpad.left = down;
                        Some(InputEvent::Hat(self.dpad.direction()))
                    }
                    Key::BTN_DPAD_RIGHT => {
                        self.dpad.right = down;
                        Some(InputEvent::Hat(self.dpad.direction()))
                    }
                    other => {
                        let code = other.code();
                        if code >= 0x100 {
                            Some(InputEvent::Button((code - 0x100) as usize + 1, down))
                        } else {
                            None
                        }
                    }
                }
            }
            InputEventKind::AbsAxis(axis) => {
                let raw = ev.value();
                match axis {
                    AbsoluteAxisType::ABS_X => {
                        Some(InputEvent::Axis("x".into(), self.normalize_stick(axis, raw)))
                    }
                    AbsoluteAxisType::ABS_Y => {
                        Some(InputEvent::Axis("y".into(), self.normalize_stick(axis, raw)))
                    }
                    AbsoluteAxisType::ABS_RX => Some(InputEvent::Axis(
                        "rx".into(),
                        self.normalize_stick(axis, raw),
                    )),
                    AbsoluteAxisType::ABS_RY => Some(InputEvent::Axis(
                        "ry".into(),
                        self.normalize_stick(axis, raw),
                    )),
                    AbsoluteAxisType::ABS_Z => {
                        if self.has_rx_ry {
                            Some(InputEvent::Trigger(
                                "lt".into(),
                                self.normalize_trigger(axis, raw),
                            ))
                        } else {
                            Some(InputEvent::Axis(
                                "rx".into(),
                                self.normalize_stick(axis, raw),
                            ))
                        }
                    }
                    AbsoluteAxisType::ABS_RZ => {
                        if self.has_rx_ry {
                            Some(InputEvent::Trigger(
                                "rt".into(),
                                self.normalize_trigger(axis, raw),
                            ))
                        } else {
                            Some(InputEvent::Axis(
                                "ry".into(),
                                self.normalize_stick(axis, raw),
                            ))
                        }
                    }
                    AbsoluteAxisType::ABS_BRAKE => Some(InputEvent::Trigger(
                        "lt".into(),
                        self.normalize_trigger(axis, raw),
                    )),
                    AbsoluteAxisType::ABS_GAS => Some(InputEvent::Trigger(
                        "rt".into(),
                        self.normalize_trigger(axis, raw),
                    )),
                    AbsoluteAxisType::ABS_HAT0X => {
                        self.dpad.set_hat_x(raw);
                        Some(InputEvent::Hat(self.dpad.direction()))
                    }
                    AbsoluteAxisType::ABS_HAT0Y => {
                        self.dpad.set_hat_y(raw);
                        Some(InputEvent::Hat(self.dpad.direction()))
                    }
                    _ => None,
                }
            }
            _ => None,
        }
    }
}

fn is_gamepad(device: &Device) -> bool {
    let Some(keys) = device.supported_keys() else {
        return false;
    };
    keys.contains(Key::BTN_SOUTH)
        || keys.contains(Key::BTN_EAST)
        || keys.contains(Key::BTN_TRIGGER)
        || keys.contains(Key::BTN_THUMB)
}

fn is_supported_8bitdo_or_bluetooth(name: &str, vendor: u16, bus: u16) -> bool {
    // 0x05 = BUS_BLUETOOTH; always match Bluetooth gamepads (just like macOS GameController),
    // and match 8BitDo (0x2DC8) / Nintendo Switch Pro (0x057E) / Xbox (0x045E) / Sony (0x054C) over USB too.
    if bus == 0x05 || vendor == EIGHTBITDO_VENDOR_ID {
        return true;
    }
    let lower = name.to_lowercase();
    lower.contains("8bitdo") || lower.contains("pro controller") || lower.contains("xbox")
}

/// Runs a background thread scanning `/dev/input/event*` for gamepads and emitting `InputEvent`s.
pub fn spawn_linux_gamepad_listener<FEvent, FDevices>(
    stop: Arc<AtomicBool>,
    match_any: Arc<AtomicBool>,
    on_event: FEvent,
    on_devices_changed: FDevices,
) -> thread::JoinHandle<()>
where
    FEvent: Fn(InputEvent) + Send + 'static,
    FDevices: Fn(Vec<String>) + Send + 'static,
{
    thread::spawn(move || {
        let mut open_devices: Vec<OpenGamepad> = Vec::new();
        let mut last_scan = std::time::Instant::now() - Duration::from_secs(5);
        let mut last_match_any = match_any.load(Ordering::Relaxed);

        while !stop.load(Ordering::Relaxed) {
            let current_match_any = match_any.load(Ordering::Relaxed);
            if current_match_any != last_match_any {
                last_match_any = current_match_any;
                open_devices.clear();
                last_scan = std::time::Instant::now() - Duration::from_secs(5);
            }

            // Rescan `/dev/input/event*` once per second for newly connected USB/Bluetooth controllers.
            if last_scan.elapsed() >= Duration::from_secs(1) {
                last_scan = std::time::Instant::now();
                let known_paths: HashSet<PathBuf> =
                    open_devices.iter().map(|d| d.path.clone()).collect();
                let mut changed = false;

                if let Ok(entries) = std::fs::read_dir("/dev/input") {
                    for entry in entries.flatten() {
                        let path = entry.path();
                        let is_event = entry
                            .file_name()
                            .to_str()
                            .map(|n| n.starts_with("event"))
                            .unwrap_or(false);
                        if !is_event || known_paths.contains(&path) {
                            continue;
                        }
                        if let Some(gp) = OpenGamepad::open(path, current_match_any) {
                            open_devices.push(gp);
                            changed = true;
                        }
                    }
                }

                if changed {
                    let names: Vec<String> = open_devices.iter().map(|d| d.name.clone()).collect();
                    on_devices_changed(names);
                }
            }

            // Drain events from every connected gamepad.
            let mut disconnected_indices = Vec::new();
            for (idx, gp) in open_devices.iter_mut().enumerate() {
                let fetched: Result<Vec<EvInputEvent>, std::io::Error> =
                    gp.device.fetch_events().map(|events| events.collect());
                match fetched {
                    Ok(collected) => {
                        for ev in collected {
                            if let Some(mapped) = gp.translate_event(ev) {
                                on_event(mapped);
                            }
                        }
                    }
                    Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => {}
                    Err(_) => {
                        disconnected_indices.push(idx);
                    }
                }
            }

            if !disconnected_indices.is_empty() {
                for idx in disconnected_indices.into_iter().rev() {
                    open_devices.remove(idx);
                }
                let names: Vec<String> = open_devices.iter().map(|d| d.name.clone()).collect();
                on_devices_changed(names);
            }

            thread::sleep(Duration::from_millis(4));
        }
    })
}
