use crate::config::{default_config_path, KeymapConfig};
use crate::mapper::{InputEvent, Mapper};
use crate::shortcut::{parse_shortcut, Shortcut};
use std::collections::{BTreeMap, HashMap};
use std::path::PathBuf;
use std::sync::{
    atomic::{AtomicBool, Ordering},
    Arc, Mutex,
};

#[cfg(target_os = "linux")]
use crate::linux_backend::{self, LinuxKeyPoster as PlatformKeyPoster};
#[cfg(target_os = "macos")]
use crate::macos_backend::{self, MacKeyPoster as PlatformKeyPoster};

#[cfg(not(any(target_os = "linux", target_os = "macos")))]
#[derive(Default)]
struct PlatformKeyPoster;

#[cfg(not(any(target_os = "linux", target_os = "macos")))]
impl PlatformKeyPoster {
    fn new() -> Self {
        Self
    }
    fn is_ready(&self) -> bool {
        false
    }
    fn press(&self, _shortcut: &Shortcut) {}
    fn release(&self, _shortcut: &Shortcut) {}
}

/// Snapshot emitted to the UI whenever controller state, presses, or stick/trigger axes change.
#[derive(Debug, Clone, PartialEq)]
pub struct EngineSnapshot {
    pub seq: u64,
    pub platform: String,
    pub devices: Vec<String>,
    pub pressed: Vec<String>,
    pub last_pressed: String,
    pub last_press_seq: u64,
    pub left_x: f64,
    pub left_y: f64,
    pub right_x: f64,
    pub right_y: f64,
    pub left_trigger: f64,
    pub right_trigger: f64,
    pub permission_ok: bool,
    pub permission_detail: String,
}

#[derive(Debug, Clone)]
pub struct PermissionInfo {
    pub ok: bool,
    pub platform: String,
    pub detail: String,
}

struct SharedState {
    seq: u64,
    mapper: Mapper,
    active_mode: bool,
    devices: Vec<String>,
    parsed_shortcuts: HashMap<String, Shortcut>,
    held_shortcuts: HashMap<String, Shortcut>,
    last_pressed: String,
    last_press_seq: u64,
    left_x: f64,
    left_y: f64,
    right_x: f64,
    right_y: f64,
    left_trigger: f64,
    right_trigger: f64,
}

impl SharedState {
    fn new() -> Self {
        Self {
            seq: 0,
            mapper: Mapper::new(0.5),
            active_mode: false,
            devices: Vec::new(),
            parsed_shortcuts: HashMap::new(),
            held_shortcuts: HashMap::new(),
            last_pressed: String::new(),
            last_press_seq: 0,
            left_x: 0.0,
            left_y: 0.0,
            right_x: 0.0,
            right_y: 0.0,
            left_trigger: 0.0,
            right_trigger: 0.0,
        }
    }

    fn snapshot(&self, perm: &PermissionInfo) -> EngineSnapshot {
        EngineSnapshot {
            seq: self.seq,
            platform: perm.platform.clone(),
            devices: self.devices.clone(),
            pressed: self.mapper.pressed().iter().cloned().collect(),
            last_pressed: self.last_pressed.clone(),
            last_press_seq: self.last_press_seq,
            left_x: self.left_x,
            left_y: self.left_y,
            right_x: self.right_x,
            right_y: self.right_y,
            left_trigger: self.left_trigger,
            right_trigger: self.right_trigger,
            permission_ok: perm.ok,
            permission_detail: perm.detail.clone(),
        }
    }
}

/// Cross-platform controller + key injection engine shared by the Exact native module and Linux CLI.
pub struct KeybitdoEngine {
    state: Arc<Mutex<SharedState>>,
    poster: Arc<PlatformKeyPoster>,
    match_any: Arc<AtomicBool>,
    listeners: Arc<Mutex<Vec<Box<dyn Fn(EngineSnapshot) + Send>>>>,
    stop: Arc<AtomicBool>,
    started: AtomicBool,
}

impl Default for KeybitdoEngine {
    fn default() -> Self {
        Self::new()
    }
}

impl KeybitdoEngine {
    pub fn new() -> Self {
        Self {
            state: Arc::new(Mutex::new(SharedState::new())),
            poster: Arc::new(PlatformKeyPoster::new()),
            match_any: Arc::new(AtomicBool::new(true)),
            listeners: Arc::new(Mutex::new(Vec::new())),
            stop: Arc::new(AtomicBool::new(false)),
            started: AtomicBool::new(false),
        }
    }

    pub fn platform_name() -> &'static str {
        #[cfg(target_os = "linux")]
        {
            "linux"
        }
        #[cfg(target_os = "macos")]
        {
            "macos"
        }
        #[cfg(not(any(target_os = "linux", target_os = "macos")))]
        {
            "other"
        }
    }

    pub fn check_permissions(&self) -> PermissionInfo {
        #[cfg(target_os = "linux")]
        {
            let p = linux_backend::check_permissions();
            return PermissionInfo {
                ok: p.uinput_writable && p.input_readable,
                platform: "linux".into(),
                detail: p.detail,
            };
        }
        #[cfg(target_os = "macos")]
        {
            let ok = macos_backend::is_accessibility_trusted();
            return PermissionInfo {
                ok,
                platform: "macos".into(),
                detail: if ok {
                    "macOS Accessibility permission granted".into()
                } else {
                    "Enable Accessibility permission in System Settings → Privacy & Security → Accessibility to send shortcuts."
                        .into()
                },
            };
        }
        #[cfg(not(any(target_os = "linux", target_os = "macos")))]
        {
            PermissionInfo {
                ok: false,
                platform: "other".into(),
                detail: "Native key injection is available on Linux and macOS.".into(),
            }
        }
    }

    pub fn request_permissions(&self) -> PermissionInfo {
        #[cfg(target_os = "macos")]
        {
            let ok = macos_backend::request_accessibility();
            let perm = PermissionInfo {
                ok,
                platform: "macos".into(),
                detail: if ok {
                    "macOS Accessibility permission granted".into()
                } else {
                    "Enable Accessibility permission in System Settings → Privacy & Security → Accessibility to send shortcuts."
                        .into()
                },
            };
            let mut guard = self.state.lock().unwrap();
            guard.seq += 1;
            let snap = guard.snapshot(&perm);
            drop(guard);
            Self::broadcast(&self.listeners, snap);
            return perm;
        }
        #[cfg(not(target_os = "macos"))]
        {
            let perm = self.check_permissions();
            let mut guard = self.state.lock().unwrap();
            guard.seq += 1;
            let snap = guard.snapshot(&perm);
            drop(guard);
            Self::broadcast(&self.listeners, snap);
            perm
        }
    }

    pub fn ensure_started(&self, match_any: bool) {
        self.match_any.store(match_any, Ordering::Relaxed);
        if self.started.swap(true, Ordering::SeqCst) {
            return;
        }
        #[cfg(target_os = "macos")]
        {
            let state = self.state.clone();
            let poster = self.poster.clone();
            let listeners = self.listeners.clone();
            let stop = self.stop.clone();

            let state_dev = state.clone();
            let poster_dev = poster.clone();
            let listeners_dev = listeners.clone();

            macos_backend::spawn_macos_gamepad_listener(
                stop,
                move |event| {
                    Self::dispatch_input(&state, &poster, &listeners, event);
                },
                move |devices| {
                    let mut guard = state_dev.lock().unwrap();
                    if devices.is_empty() {
                        Self::release_all_locked(&mut guard, &poster_dev);
                    }
                    guard.devices = devices;
                    guard.seq += 1;
                    let ok = macos_backend::is_accessibility_trusted();
                    let perm = PermissionInfo {
                        ok,
                        platform: "macos".into(),
                        detail: if ok {
                            String::new()
                        } else {
                            "Accessibility permission is required to send shortcuts to other apps."
                                .into()
                        },
                    };
                    let snap = guard.snapshot(&perm);
                    drop(guard);
                    Self::broadcast(&listeners_dev, snap);
                },
            );
        }
        #[cfg(target_os = "linux")]
        {
            let state = self.state.clone();
            let poster = self.poster.clone();
            let listeners = self.listeners.clone();
            let stop = self.stop.clone();
            let match_any_flag = self.match_any.clone();

            let state_dev = state.clone();
            let poster_dev = poster.clone();
            let listeners_dev = listeners.clone();

            linux_backend::spawn_linux_gamepad_listener(
                stop,
                match_any_flag,
                move |event| {
                    Self::dispatch_input(&state, &poster, &listeners, event);
                },
                move |devices| {
                    let mut guard = state_dev.lock().unwrap();
                    if devices.is_empty() {
                        Self::release_all_locked(&mut guard, &poster_dev);
                    }
                    guard.devices = devices;
                    guard.seq += 1;
                    let perm = {
                        let p = linux_backend::check_permissions();
                        PermissionInfo {
                            ok: p.uinput_writable && p.input_readable,
                            platform: "linux".into(),
                            detail: p.detail,
                        }
                    };
                    let snap = guard.snapshot(&perm);
                    drop(guard);
                    Self::broadcast(&listeners_dev, snap);
                },
            );
        }
    }

    pub fn set_match_any(&self, match_any: bool) {
        self.match_any.store(match_any, Ordering::Relaxed);
    }

    pub fn subscribe(&self, callback: impl Fn(EngineSnapshot) + Send + 'static) -> EngineSnapshot {
        let snap = self.current_snapshot();
        self.listeners.lock().unwrap().push(Box::new(callback));
        snap
    }

    pub fn current_snapshot(&self) -> EngineSnapshot {
        let perm = self.check_permissions();
        self.state.lock().unwrap().snapshot(&perm)
    }

    pub fn set_active_mode(&self, active: bool) {
        let mut guard = self.state.lock().unwrap();
        if guard.active_mode == active {
            return;
        }
        guard.active_mode = active;
        if !active {
            Self::release_all_locked(&mut guard, &self.poster);
        }
        guard.seq += 1;
        let perm = self.check_permissions();
        let snap = guard.snapshot(&perm);
        drop(guard);
        Self::broadcast(&self.listeners, snap);
    }

    pub fn apply_keymap(&self, deadzone: f64, mappings: &BTreeMap<String, String>) -> Result<(), String> {
        let mut parsed = HashMap::new();
        for (control, shortcut_str) in mappings {
            if shortcut_str.trim().is_empty() {
                continue;
            }
            if let Ok(sc) = parse_shortcut(shortcut_str) {
                parsed.insert(control.clone(), sc);
            }
        }
        let mut guard = self.state.lock().unwrap();
        Self::release_all_locked(&mut guard, &self.poster);
        guard.mapper.deadzone = deadzone.clamp(0.1, 0.9);
        guard.parsed_shortcuts = parsed;
        Ok(())
    }

    pub fn load_default_keymap(&self) -> (PathBuf, KeymapConfig, bool) {
        let path = default_config_path();
        if path.exists() {
            if let Ok(cfg) = KeymapConfig::load(&path) {
                let _ = self.apply_keymap(cfg.effective_deadzone(), &cfg.map);
                return (path, cfg, false);
            }
        }
        let example = KeymapConfig::example();
        let _ = self.apply_keymap(example.effective_deadzone(), &example.map);
        (path, example, true)
    }

    pub fn load_keymap_file(&self, path: &str) -> Result<KeymapConfig, String> {
        let cfg = KeymapConfig::load(path)?;
        self.apply_keymap(cfg.effective_deadzone(), &cfg.map)?;
        Ok(cfg)
    }

    pub fn save_keymap_file(
        &self,
        path: &str,
        deadzone: f64,
        mappings: BTreeMap<String, String>,
    ) -> Result<(), String> {
        let cfg = KeymapConfig {
            deadzone: Some((deadzone * 20.0).round() / 20.0),
            map: mappings,
        };
        cfg.save(path)?;
        self.apply_keymap(cfg.effective_deadzone(), &cfg.map)?;
        Ok(())
    }

    /// Injects a synthetic input event (useful for tests or UI testing).
    pub fn inject_input(&self, event: InputEvent) {
        Self::dispatch_input(&self.state, &self.poster, &self.listeners, event);
    }

    fn dispatch_input(
        state: &Arc<Mutex<SharedState>>,
        poster: &Arc<PlatformKeyPoster>,
        listeners: &Arc<Mutex<Vec<Box<dyn Fn(EngineSnapshot) + Send>>>>,
        event: InputEvent,
    ) {
        let mut guard = state.lock().unwrap();
        match &event {
            InputEvent::Axis(name, value) => match name.as_str() {
                "x" => guard.left_x = *value,
                "y" => guard.left_y = *value,
                "rx" => guard.right_x = *value,
                "ry" => guard.right_y = *value,
                _ => {}
            },
            InputEvent::Trigger(name, value) => match name.as_str() {
                "lt" => guard.left_trigger = *value,
                "rt" => guard.right_trigger = *value,
                _ => {}
            },
            _ => {}
        }

        let transitions = guard.mapper.handle(&event);
        for tr in &transitions {
            if tr.pressed {
                guard.last_pressed = tr.name.clone();
                guard.last_press_seq += 1;
            }
            if guard.active_mode {
                if tr.pressed {
                    if let Some(sc) = guard.parsed_shortcuts.get(&tr.name).cloned() {
                        guard.held_shortcuts.insert(tr.name.clone(), sc.clone());
                        poster.press(&sc);
                    }
                } else if let Some(sc) = guard.held_shortcuts.remove(&tr.name) {
                    poster.release(&sc);
                }
            }
        }

        guard.seq += 1;
        let ok = poster.is_ready();
        let detail = if ok {
            String::new()
        } else {
            #[cfg(target_os = "macos")]
            {
                "Enable Accessibility permission in System Settings → Privacy & Security → Accessibility to send shortcuts."
                    .into()
            }
            #[cfg(target_os = "linux")]
            {
                linux_backend::check_permissions().detail
            }
            #[cfg(not(any(target_os = "linux", target_os = "macos")))]
            {
                String::new()
            }
        };
        let perm = PermissionInfo {
            ok,
            platform: Self::platform_name().into(),
            detail,
        };
        let snap = guard.snapshot(&perm);
        drop(guard);
        Self::broadcast(listeners, snap);
    }

    fn release_all_locked(guard: &mut SharedState, poster: &PlatformKeyPoster) {
        let released = guard.mapper.release_all();
        for ev in released {
            if let Some(sc) = guard.held_shortcuts.remove(&ev.name) {
                poster.release(&sc);
            }
        }
        for (_, sc) in guard.held_shortcuts.drain() {
            poster.release(&sc);
        }
        guard.left_x = 0.0;
        guard.left_y = 0.0;
        guard.right_x = 0.0;
        guard.right_y = 0.0;
        guard.left_trigger = 0.0;
        guard.right_trigger = 0.0;
    }

    fn broadcast(
        listeners: &Arc<Mutex<Vec<Box<dyn Fn(EngineSnapshot) + Send>>>>,
        snap: EngineSnapshot,
    ) {
        let guard = listeners.lock().unwrap();
        for cb in guard.iter() {
            cb(snap.clone());
        }
    }
}

impl Drop for KeybitdoEngine {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::Relaxed);
        let mut guard = self.state.lock().unwrap();
        Self::release_all_locked(&mut guard, &self.poster);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::AtomicUsize;

    #[test]
    fn engine_tracks_presses_and_notifies_subscribers() {
        let engine = KeybitdoEngine::new();
        let count = Arc::new(AtomicUsize::new(0));
        let count_cb = count.clone();
        let initial = engine.subscribe(move |_| {
            count_cb.fetch_add(1, Ordering::SeqCst);
        });
        assert_eq!(initial.seq, 0);
        assert!(initial.pressed.is_empty());

        engine.inject_input(InputEvent::NamedButton("south".into(), true));
        let after_down = engine.current_snapshot();
        assert_eq!(after_down.pressed, vec!["south".to_string()]);
        assert_eq!(after_down.last_pressed, "south");
        assert_eq!(count.load(Ordering::SeqCst), 1);

        engine.inject_input(InputEvent::NamedButton("south".into(), false));
        let after_up = engine.current_snapshot();
        assert!(after_up.pressed.is_empty());
        assert_eq!(count.load(Ordering::SeqCst), 2);
    }

    #[test]
    fn engine_saves_and_reloads_keymap_file() {
        let engine = KeybitdoEngine::new();
        let tmp = std::env::temp_dir().join(format!("keybitdo-test-{}.json", std::process::id()));
        let mut map = BTreeMap::new();
        map.insert("south".into(), "space".into());
        map.insert("lb".into(), "super+tab".into());

        engine
            .save_keymap_file(tmp.to_str().unwrap(), 0.45, map.clone())
            .unwrap();
        let loaded = engine.load_keymap_file(tmp.to_str().unwrap()).unwrap();
        assert_eq!(loaded.effective_deadzone(), 0.45);
        assert_eq!(loaded.map, map);
        let _ = std::fs::remove_file(&tmp);
    }
}
