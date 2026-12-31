use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};

/// Persisted JSON configuration for `keybitdo`, wire-compatible with `keymap.example.json`
/// and the Swift macOS app (`Sources/KeybitdoCore/KeymapConfig.swift`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct KeymapConfig {
    #[serde(default = "default_deadzone")]
    pub deadzone: Option<f64>,
    #[serde(default)]
    pub map: BTreeMap<String, String>,
}

fn default_deadzone() -> Option<f64> {
    Some(0.5)
}

impl Default for KeymapConfig {
    fn default() -> Self {
        Self {
            deadzone: Some(0.5),
            map: BTreeMap::new(),
        }
    }
}

impl KeymapConfig {
    pub fn effective_deadzone(&self) -> f64 {
        self.deadzone.unwrap_or(0.5).clamp(0.1, 0.9)
    }

    pub fn load(path: impl AsRef<Path>) -> Result<Self, String> {
        let data = fs::read_to_string(path.as_ref())
            .map_err(|e| format!("could not read {}: {e}", path.as_ref().display()))?;
        serde_json::from_str(&data)
            .map_err(|e| format!("invalid JSON in {}: {e}", path.as_ref().display()))
    }

    pub fn to_pretty_json(&self) -> Result<String, String> {
        let mut json =
            serde_json::to_string_pretty(self).map_err(|e| format!("JSON encode error: {e}"))?;
        json.push('\n');
        Ok(json)
    }

    pub fn save(&self, path: impl AsRef<Path>) -> Result<(), String> {
        let path = path.as_ref();
        if let Some(parent) = path.parent() {
            if !parent.as_os_str().is_empty() {
                fs::create_dir_all(parent)
                    .map_err(|e| format!("could not create {}: {e}", parent.display()))?;
            }
        }
        let json = self.to_pretty_json()?;
        // Atomic write via temp sibling file so external editors never see a half-written JSON.
        let tmp_path = path.with_extension("json.tmp");
        fs::write(&tmp_path, json.as_bytes())
            .map_err(|e| format!("could not write {}: {e}", tmp_path.display()))?;
        fs::rename(&tmp_path, path)
            .map_err(|e| format!("could not replace {}: {e}", path.display()))
    }

    /// Starter keymap matching `keymap.example.json` (adapted cleanly to work on Ubuntu & macOS).
    pub fn example() -> Self {
        let mut map = BTreeMap::new();
        map.insert("south".into(), "space".into());
        map.insert("east".into(), "return".into());
        map.insert("lb".into(), "cmd+tab".into());
        map.insert("start".into(), "cmd+shift+4".into());
        map.insert("hat_up".into(), "up".into());
        map.insert("hat_down".into(), "down".into());
        map.insert("hat_left".into(), "ctrl+left".into());
        map.insert("hat_right".into(), "ctrl+right".into());
        map.insert("axis_x_neg".into(), "left".into());
        map.insert("axis_x_pos".into(), "right".into());
        map.insert("rt".into(), "shift".into());
        Self {
            deadzone: Some(0.5),
            map,
        }
    }
}

/// Resolves the default `keymap.json` path (current dir, repo parent dir if running from `exact/`,
/// XDG config dir on Linux, or `~/.config/keybitdo/keymap.json` fallback).
pub fn default_config_path() -> PathBuf {
    if let Ok(cwd) = std::env::current_dir() {
        let local = cwd.join("keymap.json");
        if local.exists() {
            return local;
        }
        if let Some(parent) = cwd.parent() {
            let parent_keymap = parent.join("keymap.json");
            if parent_keymap.exists() {
                return parent_keymap;
            }
        }
    }
    if let Ok(xdg) = std::env::var("XDG_CONFIG_HOME") {
        if !xdg.trim().is_empty() {
            return PathBuf::from(xdg).join("keybitdo").join("keymap.json");
        }
    }
    if let Ok(home) = std::env::var("HOME") {
        if !home.trim().is_empty() {
            return PathBuf::from(home)
                .join(".config")
                .join("keybitdo")
                .join("keymap.json");
        }
    }
    PathBuf::from("keymap.json")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn round_trips_example_schema() {
        let cfg = KeymapConfig::example();
        let json = cfg.to_pretty_json().unwrap();
        let decoded: KeymapConfig = serde_json::from_str(&json).unwrap();
        assert_eq!(cfg, decoded);
        assert_eq!(decoded.effective_deadzone(), 0.5);
    }

    #[test]
    fn decodes_minimal_json() {
        let raw = r#"{ "map": { "south": "space" } }"#;
        let decoded: KeymapConfig = serde_json::from_str(raw).unwrap();
        assert_eq!(decoded.effective_deadzone(), 0.5);
        assert_eq!(decoded.map.get("south").map(String::as_str), Some("space"));
    }
}
