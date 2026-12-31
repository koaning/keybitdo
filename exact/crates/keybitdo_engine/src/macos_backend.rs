#![cfg(target_os = "macos")]

use crate::mapper::{DpadState, InputEvent};
use crate::shortcut::Shortcut;
use std::collections::{HashMap, HashSet};
use std::ffi::{c_char, c_void, CStr};
use std::mem::transmute;
use std::sync::{
    atomic::{AtomicBool, Ordering},
    Arc,
};
use std::thread;
use std::time::Duration;

type CGEventSourceRef = *mut c_void;
type CGEventRef = *mut c_void;
type CFTypeRef = *const c_void;
type CFAllocatorRef = *const c_void;
type CFDictionaryRef = *const c_void;
type CFStringRef = *const c_void;
type Id = *mut c_void;
type Sel = *mut c_void;

const K_CG_EVENT_SOURCE_STATE_HID_SYSTEM_STATE: i32 = 1;
const K_CG_HID_EVENT_TAP: u32 = 0;

#[link(name = "ApplicationServices", kind = "framework")]
extern "C" {
    fn AXIsProcessTrusted() -> bool;
    fn AXIsProcessTrustedWithOptions(options: CFDictionaryRef) -> bool;
    static kAXTrustedCheckOptionPrompt: CFStringRef;
}

#[link(name = "CoreGraphics", kind = "framework")]
extern "C" {
    fn CGEventSourceCreate(state_id: i32) -> CGEventSourceRef;
    fn CGEventCreateKeyboardEvent(
        source: CGEventSourceRef,
        virtual_key: u16,
        key_down: bool,
    ) -> CGEventRef;
    fn CGEventSetFlags(event: CGEventRef, flags: u64);
    fn CGEventPost(tap: u32, event: CGEventRef);
}

#[link(name = "CoreFoundation", kind = "framework")]
extern "C" {
    fn CFRelease(cf: CFTypeRef);
    fn CFDictionaryCreate(
        allocator: CFAllocatorRef,
        keys: *const *const c_void,
        values: *const *const c_void,
        num_values: isize,
        key_callbacks: *const c_void,
        value_callbacks: *const c_void,
    ) -> CFDictionaryRef;
    fn CFRunLoopRunInMode(mode: CFStringRef, seconds: f64, return_after_source_handled: u8) -> i32;
    static kCFBooleanTrue: CFTypeRef;
    static kCFRunLoopDefaultMode: CFStringRef;
    static kCFTypeDictionaryKeyCallBacks: c_void;
    static kCFTypeDictionaryValueCallBacks: c_void;
}

#[link(name = "Foundation", kind = "framework")]
extern "C" {}

#[link(name = "GameController", kind = "framework")]
extern "C" {
    static GCInputButtonShare: Id;
}

#[link(name = "objc")]
extern "C" {
    fn objc_getClass(name: *const c_char) -> Id;
    fn sel_registerName(name: *const c_char) -> Sel;
    fn objc_msgSend();
    fn objc_autoreleasePoolPush() -> *mut c_void;
    fn objc_autoreleasePoolPop(pool: *mut c_void);
}

pub fn is_accessibility_trusted() -> bool {
    unsafe { AXIsProcessTrusted() }
}

/// Prompts macOS to open the Accessibility permission dialog and returns current trust state.
pub fn request_accessibility() -> bool {
    unsafe {
        let key = kAXTrustedCheckOptionPrompt as *const c_void;
        let val = kCFBooleanTrue;
        let dict = CFDictionaryCreate(
            std::ptr::null(),
            &key,
            &val,
            1,
            &kCFTypeDictionaryKeyCallBacks,
            &kCFTypeDictionaryValueCallBacks,
        );
        let trusted = AXIsProcessTrustedWithOptions(dict);
        if !dict.is_null() {
            CFRelease(dict);
        }
        trusted
    }
}

/// Posts keyboard shortcuts on macOS via `CGEventPost`.
pub struct MacKeyPoster;

impl Default for MacKeyPoster {
    fn default() -> Self {
        Self
    }
}

impl MacKeyPoster {
    pub fn new() -> Self {
        Self
    }

    pub fn is_ready(&self) -> bool {
        is_accessibility_trusted()
    }

    pub fn press(&self, shortcut: &Shortcut) {
        unsafe {
            let source = CGEventSourceCreate(K_CG_EVENT_SOURCE_STATE_HID_SYSTEM_STATE);
            let mut flags: u64 = 0;
            for modifier in &shortcut.modifiers {
                flags |= modifier.macos_event_flag();
                post(source, modifier.macos_key_code(), true, flags);
            }
            post(source, shortcut.primary.macos_key_code(), true, flags);
            if !source.is_null() {
                CFRelease(source);
            }
        }
    }

    pub fn release(&self, shortcut: &Shortcut) {
        unsafe {
            let source = CGEventSourceCreate(K_CG_EVENT_SOURCE_STATE_HID_SYSTEM_STATE);
            let mut flags: u64 = shortcut
                .modifiers
                .iter()
                .fold(0u64, |acc, m| acc | m.macos_event_flag());
            post(source, shortcut.primary.macos_key_code(), false, flags);
            for modifier in shortcut.modifiers.iter().rev() {
                flags &= !modifier.macos_event_flag();
                post(source, modifier.macos_key_code(), false, flags);
            }
            if !source.is_null() {
                CFRelease(source);
            }
        }
    }
}

unsafe fn post(source: CGEventSourceRef, key: u16, down: bool, flags: u64) {
    let event = CGEventCreateKeyboardEvent(source, key, down);
    if !event.is_null() {
        CGEventSetFlags(event, flags);
        CGEventPost(K_CG_HID_EVENT_TAP, event);
        CFRelease(event);
    }
}

// MARK: - Objective-C Runtime Helpers for Apple GameController.framework

#[inline]
unsafe fn sel(name: &[u8]) -> Sel {
    sel_registerName(name.as_ptr() as *const c_char)
}

#[inline]
unsafe fn msg_id(obj: Id, s: Sel) -> Id {
    if obj.is_null() {
        return std::ptr::null_mut();
    }
    let f: extern "C" fn(Id, Sel) -> Id = transmute(objc_msgSend as *const c_void);
    f(obj, s)
}

#[inline]
unsafe fn msg_id_1(obj: Id, s: Sel, arg: Id) -> Id {
    if obj.is_null() || arg.is_null() {
        return std::ptr::null_mut();
    }
    let f: extern "C" fn(Id, Sel, Id) -> Id = transmute(objc_msgSend as *const c_void);
    f(obj, s, arg)
}

#[inline]
unsafe fn msg_void_bool(obj: Id, s: Sel, arg: i8) {
    if obj.is_null() {
        return;
    }
    let f: extern "C" fn(Id, Sel, i8) = transmute(objc_msgSend as *const c_void);
    f(obj, s, arg);
}

#[inline]
unsafe fn msg_bool(obj: Id, s: Sel) -> bool {
    if obj.is_null() {
        return false;
    }
    let f: extern "C" fn(Id, Sel) -> i8 = transmute(objc_msgSend as *const c_void);
    f(obj, s) != 0
}

#[inline]
unsafe fn msg_f32(obj: Id, s: Sel) -> f32 {
    if obj.is_null() {
        return 0.0;
    }
    let f: extern "C" fn(Id, Sel) -> f32 = transmute(objc_msgSend as *const c_void);
    f(obj, s)
}

#[inline]
unsafe fn msg_usize(obj: Id, s: Sel) -> usize {
    if obj.is_null() {
        return 0;
    }
    let f: extern "C" fn(Id, Sel) -> usize = transmute(objc_msgSend as *const c_void);
    f(obj, s)
}

#[inline]
unsafe fn msg_isize(obj: Id, s: Sel) -> isize {
    if obj.is_null() {
        return -1;
    }
    let f: extern "C" fn(Id, Sel) -> isize = transmute(objc_msgSend as *const c_void);
    f(obj, s)
}

#[inline]
unsafe fn msg_void_isize(obj: Id, s: Sel, arg: isize) {
    if obj.is_null() {
        return;
    }
    let f: extern "C" fn(Id, Sel, isize) = transmute(objc_msgSend as *const c_void);
    f(obj, s, arg);
}

#[inline]
unsafe fn msg_object_at(arr: Id, s: Sel, idx: usize) -> Id {
    if arr.is_null() {
        return std::ptr::null_mut();
    }
    let f: extern "C" fn(Id, Sel, usize) -> Id = transmute(objc_msgSend as *const c_void);
    f(arr, s, idx)
}

unsafe fn nsstring_to_rust(obj: Id, sel_utf8: Sel) -> Option<String> {
    if obj.is_null() {
        return None;
    }
    let f: extern "C" fn(Id, Sel) -> *const c_char = transmute(objc_msgSend as *const c_void);
    let ptr = f(obj, sel_utf8);
    if ptr.is_null() {
        return None;
    }
    Some(CStr::from_ptr(ptr).to_string_lossy().into_owned())
}

struct GcSelectors {
    gc_controller_cls: Id,
    set_monitor_bg: Sel,
    controllers: Sel,
    count: Sel,
    object_at_index: Sel,
    object_for_key: Sel,
    utf8_string: Sel,
    vendor_name: Sel,
    product_category: Sel,
    player_index: Sel,
    set_player_index: Sel,
    extended_gamepad: Sel,
    micro_gamepad: Sel,
    button_a: Sel,
    button_b: Sel,
    button_x: Sel,
    button_y: Sel,
    left_shoulder: Sel,
    right_shoulder: Sel,
    left_trigger: Sel,
    right_trigger: Sel,
    left_thumbstick_button: Sel,
    right_thumbstick_button: Sel,
    button_menu: Sel,
    button_options: Sel,
    button_home: Sel,
    buttons: Sel,
    dpad: Sel,
    left_thumbstick: Sel,
    right_thumbstick: Sel,
    up: Sel,
    down: Sel,
    left: Sel,
    right: Sel,
    x_axis: Sel,
    y_axis: Sel,
    is_pressed: Sel,
    value: Sel,
}

impl GcSelectors {
    unsafe fn load() -> Option<Self> {
        let gc_controller_cls = objc_getClass(b"GCController\0".as_ptr() as *const c_char);
        if gc_controller_cls.is_null() {
            return None;
        }
        Some(Self {
            gc_controller_cls,
            set_monitor_bg: sel(b"setShouldMonitorBackgroundEvents:\0"),
            controllers: sel(b"controllers\0"),
            count: sel(b"count\0"),
            object_at_index: sel(b"objectAtIndex:\0"),
            object_for_key: sel(b"objectForKey:\0"),
            utf8_string: sel(b"UTF8String\0"),
            vendor_name: sel(b"vendorName\0"),
            product_category: sel(b"productCategory\0"),
            player_index: sel(b"playerIndex\0"),
            set_player_index: sel(b"setPlayerIndex:\0"),
            extended_gamepad: sel(b"extendedGamepad\0"),
            micro_gamepad: sel(b"microGamepad\0"),
            button_a: sel(b"buttonA\0"),
            button_b: sel(b"buttonB\0"),
            button_x: sel(b"buttonX\0"),
            button_y: sel(b"buttonY\0"),
            left_shoulder: sel(b"leftShoulder\0"),
            right_shoulder: sel(b"rightShoulder\0"),
            left_trigger: sel(b"leftTrigger\0"),
            right_trigger: sel(b"rightTrigger\0"),
            left_thumbstick_button: sel(b"leftThumbstickButton\0"),
            right_thumbstick_button: sel(b"rightThumbstickButton\0"),
            button_menu: sel(b"buttonMenu\0"),
            button_options: sel(b"buttonOptions\0"),
            button_home: sel(b"buttonHome\0"),
            buttons: sel(b"buttons\0"),
            dpad: sel(b"dpad\0"),
            left_thumbstick: sel(b"leftThumbstick\0"),
            right_thumbstick: sel(b"rightThumbstick\0"),
            up: sel(b"up\0"),
            down: sel(b"down\0"),
            left: sel(b"left\0"),
            right: sel(b"right\0"),
            x_axis: sel(b"xAxis\0"),
            y_axis: sel(b"yAxis\0"),
            is_pressed: sel(b"isPressed\0"),
            value: sel(b"value\0"),
        })
    }
}

/// Nintendo Switch controllers report `buttonA`/`buttonB`/`buttonX`/`buttonY` by printed
/// Nintendo label (A=east, B=south, X=north, Y=west) rather than Xbox/PlayStation position.
pub fn is_nintendo_layout(product_category: &str, vendor_name: Option<&str>) -> bool {
    let combined = format!("{} {}", product_category, vendor_name.unwrap_or("")).to_lowercase();
    combined.contains("switch") || combined.contains("joy-con") || combined.contains("nintendo")
}

pub fn describe_controller(product_category: &str, vendor_name: Option<&str>) -> String {
    if let Some(name) = vendor_name {
        if !name.is_empty() && name != product_category {
            return format!("{name} ({product_category})");
        }
    }
    if product_category.is_empty() {
        "Gamepad (GameController)".into()
    } else {
        format!("{product_category} (GameController)")
    }
}

const BUTTON_NAMES: [&str; 12] = [
    "south", "east", "west", "north", "lb", "rb", "ls", "rs", "start", "select", "home", "share",
];

#[derive(Default)]
struct ControllerTrack {
    name: String,
    nintendo_layout: bool,
    buttons: [bool; 12],
    hat: Option<u8>,
    lt: f64,
    rt: f64,
    lx: f64,
    ly: f64,
    rx: f64,
    ry: f64,
}

fn axis_changed(next: f64, prev: f64) -> bool {
    (next - prev).abs() > 0.01
        || (next == 0.0 && prev != 0.0)
        || (next.abs() >= 0.999 && prev.abs() < 0.999)
}

/// Pumps the current thread's `CFRunLoop` for up to `seconds` (needed on the main thread
/// of macOS CLI tools so `GameController.framework` delivers connect/input updates).
pub fn pump_main_runloop(seconds: f64) {
    unsafe {
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, seconds, 0);
    }
}

/// Returns the currently connected macOS GameController devices (useful for diagnostics/tests).
pub fn list_connected_controllers() -> Vec<String> {
    unsafe {
        let pool = objc_autoreleasePoolPush();
        let mut names = Vec::new();
        if let Some(s) = GcSelectors::load() {
            msg_void_bool(s.gc_controller_cls, s.set_monitor_bg, 1);
            // Pump the runloop briefly so GameController enumerates already-paired Bluetooth pads.
            CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, 0);
            let arr = msg_id(s.gc_controller_cls, s.controllers);
            let n = msg_usize(arr, s.count);
            for i in 0..n {
                let c = msg_object_at(arr, s.object_at_index, i);
                if c.is_null() {
                    continue;
                }
                let vendor = nsstring_to_rust(msg_id(c, s.vendor_name), s.utf8_string);
                let category = nsstring_to_rust(msg_id(c, s.product_category), s.utf8_string)
                    .unwrap_or_default();
                names.push(describe_controller(&category, vendor.as_deref()));
            }
        }
        objc_autoreleasePoolPop(pool);
        names.sort();
        names
    }
}

/// Runs a background thread reading macOS Bluetooth & USB gamepads via Apple's native
/// `GameController.framework` (`GCController`) with `shouldMonitorBackgroundEvents = true`
/// and Nintendo physical face-button mapping (matching `Sources/KeybitdoCore/GameControllerInput.swift`).
pub fn spawn_macos_gamepad_listener<FEvent, FDevices>(
    stop: Arc<AtomicBool>,
    on_event: FEvent,
    on_devices_changed: FDevices,
) -> thread::JoinHandle<()>
where
    FEvent: Fn(InputEvent) + Send + 'static,
    FDevices: Fn(Vec<String>) + Send + 'static,
{
    thread::spawn(move || {
        let Some(s) = (unsafe { GcSelectors::load() }) else {
            return;
        };

        // Enable background controller events so Active mode works while another app is focused.
        unsafe {
            msg_void_bool(s.gc_controller_cls, s.set_monitor_bg, 1);
        }

        let mut tracked: HashMap<usize, ControllerTrack> = HashMap::new();
        let mut last_devices: Vec<String> = Vec::new();
        let mut last_trusted = is_accessibility_trusted();
        let mut ticks: u32 = 0;

        while !stop.load(Ordering::Relaxed) {
            unsafe {
                let pool = objc_autoreleasePoolPush();
                let arr = msg_id(s.gc_controller_cls, s.controllers);
                let n = msg_usize(arr, s.count);

                let mut seen: HashSet<usize> = HashSet::with_capacity(n);
                let mut current_names: Vec<String> = Vec::with_capacity(n);

                for i in 0..n {
                    let c = msg_object_at(arr, s.object_at_index, i);
                    if c.is_null() {
                        continue;
                    }
                    let key = c as usize;
                    seen.insert(key);

                    let entry = tracked.entry(key).or_insert_with(|| {
                        if msg_isize(c, s.player_index) == -1 {
                            msg_void_isize(c, s.set_player_index, 0);
                        }
                        let vendor = nsstring_to_rust(msg_id(c, s.vendor_name), s.utf8_string);
                        let category =
                            nsstring_to_rust(msg_id(c, s.product_category), s.utf8_string)
                                .unwrap_or_default();
                        let nintendo_layout = is_nintendo_layout(&category, vendor.as_deref());
                        let name = describe_controller(&category, vendor.as_deref());
                        ControllerTrack {
                            name,
                            nintendo_layout,
                            ..ControllerTrack::default()
                        }
                    });
                    current_names.push(entry.name.clone());

                    let ext = msg_id(c, s.extended_gamepad);
                    if !ext.is_null() {
                        let btn_a = msg_bool(msg_id(ext, s.button_a), s.is_pressed);
                        let btn_b = msg_bool(msg_id(ext, s.button_b), s.is_pressed);
                        let btn_x = msg_bool(msg_id(ext, s.button_x), s.is_pressed);
                        let btn_y = msg_bool(msg_id(ext, s.button_y), s.is_pressed);

                        let (south, east, west, north) = if entry.nintendo_layout {
                            (btn_b, btn_a, btn_y, btn_x)
                        } else {
                            (btn_a, btn_b, btn_x, btn_y)
                        };

                        let lb = msg_bool(msg_id(ext, s.left_shoulder), s.is_pressed);
                        let rb = msg_bool(msg_id(ext, s.right_shoulder), s.is_pressed);
                        let ls = msg_bool(msg_id(ext, s.left_thumbstick_button), s.is_pressed);
                        let rs = msg_bool(msg_id(ext, s.right_thumbstick_button), s.is_pressed);
                        let start = msg_bool(msg_id(ext, s.button_menu), s.is_pressed);
                        let select = msg_bool(msg_id(ext, s.button_options), s.is_pressed);
                        let home = msg_bool(msg_id(ext, s.button_home), s.is_pressed);
                        let buttons_dict = msg_id(ext, s.buttons);
                        let share_btn = msg_id_1(buttons_dict, s.object_for_key, GCInputButtonShare);
                        let share = msg_bool(share_btn, s.is_pressed);

                        let next_buttons = [
                            south, east, west, north, lb, rb, ls, rs, start, select, home, share,
                        ];
                        for (idx, &pressed) in next_buttons.iter().enumerate() {
                            if pressed != entry.buttons[idx] {
                                entry.buttons[idx] = pressed;
                                on_event(InputEvent::NamedButton(
                                    BUTTON_NAMES[idx].to_string(),
                                    pressed,
                                ));
                            }
                        }

                        let dpad = msg_id(ext, s.dpad);
                        let dpad_state = DpadState {
                            up: msg_bool(msg_id(dpad, s.up), s.is_pressed),
                            down: msg_bool(msg_id(dpad, s.down), s.is_pressed),
                            left: msg_bool(msg_id(dpad, s.left), s.is_pressed),
                            right: msg_bool(msg_id(dpad, s.right), s.is_pressed),
                        };
                        let hat = dpad_state.direction();
                        if hat != entry.hat {
                            entry.hat = hat;
                            on_event(InputEvent::Hat(hat));
                        }

                        let lt = f64::from(msg_f32(msg_id(ext, s.left_trigger), s.value))
                            .clamp(0.0, 1.0);
                        if axis_changed(lt, entry.lt) {
                            entry.lt = lt;
                            on_event(InputEvent::Trigger("lt".into(), lt));
                        }

                        let rt = f64::from(msg_f32(msg_id(ext, s.right_trigger), s.value))
                            .clamp(0.0, 1.0);
                        if axis_changed(rt, entry.rt) {
                            entry.rt = rt;
                            on_event(InputEvent::Trigger("rt".into(), rt));
                        }

                        let lstick = msg_id(ext, s.left_thumbstick);
                        let lx = f64::from(msg_f32(msg_id(lstick, s.x_axis), s.value))
                            .clamp(-1.0, 1.0);
                        let raw_ly = f64::from(msg_f32(msg_id(lstick, s.y_axis), s.value))
                            .clamp(-1.0, 1.0);
                        // GameController uses +Y = up; keybitdo uses -Y = up (`axis_y_neg` = Up).
                        let ly = if raw_ly == 0.0 { 0.0 } else { -raw_ly };
                        if axis_changed(lx, entry.lx) {
                            entry.lx = lx;
                            on_event(InputEvent::Axis("x".into(), lx));
                        }
                        if axis_changed(ly, entry.ly) {
                            entry.ly = ly;
                            on_event(InputEvent::Axis("y".into(), ly));
                        }

                        let rstick = msg_id(ext, s.right_thumbstick);
                        let rx = f64::from(msg_f32(msg_id(rstick, s.x_axis), s.value))
                            .clamp(-1.0, 1.0);
                        let raw_ry = f64::from(msg_f32(msg_id(rstick, s.y_axis), s.value))
                            .clamp(-1.0, 1.0);
                        let ry = if raw_ry == 0.0 { 0.0 } else { -raw_ry };
                        if axis_changed(rx, entry.rx) {
                            entry.rx = rx;
                            on_event(InputEvent::Axis("rx".into(), rx));
                        }
                        if axis_changed(ry, entry.ry) {
                            entry.ry = ry;
                            on_event(InputEvent::Axis("ry".into(), ry));
                        }
                    } else {
                        let micro = msg_id(c, s.micro_gamepad);
                        if !micro.is_null() {
                            let south = msg_bool(msg_id(micro, s.button_a), s.is_pressed);
                            let west = msg_bool(msg_id(micro, s.button_x), s.is_pressed);
                            let start = msg_bool(msg_id(micro, s.button_menu), s.is_pressed);
                            for (idx, pressed) in [(0usize, south), (2usize, west), (8usize, start)] {
                                if pressed != entry.buttons[idx] {
                                    entry.buttons[idx] = pressed;
                                    on_event(InputEvent::NamedButton(
                                        BUTTON_NAMES[idx].to_string(),
                                        pressed,
                                    ));
                                }
                            }
                            let dpad = msg_id(micro, s.dpad);
                            let dpad_state = DpadState {
                                up: msg_bool(msg_id(dpad, s.up), s.is_pressed),
                                down: msg_bool(msg_id(dpad, s.down), s.is_pressed),
                                left: msg_bool(msg_id(dpad, s.left), s.is_pressed),
                                right: msg_bool(msg_id(dpad, s.right), s.is_pressed),
                            };
                            let hat = dpad_state.direction();
                            if hat != entry.hat {
                                entry.hat = hat;
                                on_event(InputEvent::Hat(hat));
                            }
                        }
                    }
                }

                // Prune disconnected controllers.
                let removed = tracked.len() != seen.len();
                if removed {
                    tracked.retain(|k, _| seen.contains(k));
                }

                current_names.sort();
                ticks = ticks.wrapping_add(1);
                let trusted = if ticks % 200 == 0 {
                    is_accessibility_trusted()
                } else {
                    last_trusted
                };

                if current_names != last_devices || trusted != last_trusted {
                    last_devices = current_names.clone();
                    last_trusted = trusted;
                    on_devices_changed(current_names);
                }

                // Pump this thread's CFRunLoop briefly (needed in headless CLI tools too).
                CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.008, 0);
                objc_autoreleasePoolPop(pool);
            }

            // Fallback yield if CFRunLoopRunInMode returned immediately (no sources on this thread).
            thread::sleep(Duration::from_millis(8));
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn detects_nintendo_layout() {
        assert!(is_nintendo_layout("Switch Pro Controller", Some("Pro Controller")));
        assert!(is_nintendo_layout("Nintendo Joy-Con", None));
        assert!(!is_nintendo_layout("Xbox Wireless Controller", Some("Microsoft")));
        assert!(!is_nintendo_layout("DualSense Wireless Controller", Some("Sony")));
    }

    #[test]
    fn describes_controller_like_swift_app() {
        assert_eq!(
            describe_controller("Switch Pro Controller", Some("Pro Controller")),
            "Pro Controller (Switch Pro Controller)"
        );
        assert_eq!(
            describe_controller("Xbox Controller", Some("Xbox Controller")),
            "Xbox Controller (GameController)"
        );
    }

    #[test]
    fn queries_gamecontroller_framework_safely() {
        let names = list_connected_controllers();
        // Succeeds with 0 or more controllers without crashing.
        let _ = names;
    }
}
