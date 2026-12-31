pub mod config;
pub mod engine;
#[cfg(target_os = "linux")]
pub mod linux_backend;
#[cfg(target_os = "macos")]
pub mod macos_backend;
pub mod mapper;
pub mod shortcut;

pub use config::{default_config_path, KeymapConfig};
pub use engine::{EngineSnapshot, KeybitdoEngine, PermissionInfo};
pub use mapper::{DpadState, InputEvent, Mapper, VirtualEvent};
pub use shortcut::{all_linux_key_codes, lookup_key, parse_shortcut, KeySpec, KeyTarget, Modifier, Shortcut, ShortcutError};

#[cfg(target_os = "macos")]
pub use macos_backend::pump_main_runloop;
