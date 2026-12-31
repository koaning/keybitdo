use std::collections::{BTreeMap, BTreeSet};

/// A raw input change coming from a gamepad.
#[derive(Debug, Clone, PartialEq)]
pub enum InputEvent {
    /// Generic 1-based HID/evdev button index and whether it is down.
    Button(usize, bool),
    /// A semantic button name (e.g. `south`, `east`, `lb`, `start`) and whether it is down.
    NamedButton(String, bool),
    /// Hat direction 0..=7 clockwise starting at up, or `None` when centered.
    Hat(Option<u8>),
    /// Stick axis (`x`, `y`, `rx`, `ry`, `z`, `rz`) normalized to `-1.0..=1.0`.
    Axis(String, f64),
    /// Analog trigger (`lt`, `rt`) normalized to `0.0..=1.0`.
    Trigger(String, f64),
}

/// A press or release transition of a named virtual control.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct VirtualEvent {
    pub name: String,
    pub pressed: bool,
}

impl std::fmt::Display for VirtualEvent {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{} {}", self.name, if self.pressed { "down" } else { "up" })
    }
}

/// Turns raw gamepad input events into virtual button transitions with hysteresis.
/// Mirrors `Sources/KeybitdoCore/Mapper.swift` so keymaps behave identically across macOS and Ubuntu.
#[derive(Debug, Clone)]
pub struct Mapper {
    pub deadzone: f64,
    pub release_factor: f64,
    pressed: BTreeSet<String>,
}

impl Default for Mapper {
    fn default() -> Self {
        Self::new(0.5)
    }
}

impl Mapper {
    pub fn new(deadzone: f64) -> Self {
        Self {
            deadzone,
            release_factor: 0.8,
            pressed: BTreeSet::new(),
        }
    }

    pub fn pressed(&self) -> &BTreeSet<String> {
        &self.pressed
    }

    pub fn handle(&mut self, event: &InputEvent) -> Vec<VirtualEvent> {
        match event {
            InputEvent::Button(index, down) => self.set(&format!("button_{index}"), *down),
            InputEvent::NamedButton(name, down) => self.set(name, *down),
            InputEvent::Hat(direction) => {
                let active = Self::hat_directions(*direction);
                ["hat_up", "hat_right", "hat_down", "hat_left"]
                    .iter()
                    .flat_map(|dir| self.set(dir, active.contains(*dir)))
                    .collect()
            }
            InputEvent::Axis(name, value) => {
                let pos = format!("axis_{name}_pos");
                let neg = format!("axis_{name}_neg");
                let pos_down = self.crossed(&pos, *value);
                let neg_down = self.crossed(&neg, -*value);
                let mut out = self.set(&pos, pos_down);
                out.extend(self.set(&neg, neg_down));
                out
            }
            InputEvent::Trigger(name, value) => {
                let down = self.crossed(name, *value);
                self.set(name, down)
            }
        }
    }

    /// Releases every currently held virtual control (e.g. on disconnect, mode change, or shutdown).
    pub fn release_all(&mut self) -> Vec<VirtualEvent> {
        let events = self
            .pressed
            .iter()
            .cloned()
            .map(|name| VirtualEvent {
                name,
                pressed: false,
            })
            .collect();
        self.pressed.clear();
        events
    }

    /// Converts cardinal d-pad booleans into a hat direction 0..=7 (clockwise from up),
    /// or `None` when centered or opposing directions are held.
    pub fn hat_direction(up: bool, right: bool, down: bool, left: bool) -> Option<u8> {
        match (up, right, down, left) {
            (true, false, false, false) => Some(0),
            (true, true, false, false) => Some(1),
            (false, true, false, false) => Some(2),
            (false, true, true, false) => Some(3),
            (false, false, true, false) => Some(4),
            (false, false, true, true) => Some(5),
            (false, false, false, true) => Some(6),
            (true, false, false, true) => Some(7),
            _ => None,
        }
    }

    fn hat_directions(direction: Option<u8>) -> BTreeSet<&'static str> {
        let mut set = BTreeSet::new();
        match direction {
            Some(0) => {
                set.insert("hat_up");
            }
            Some(1) => {
                set.insert("hat_up");
                set.insert("hat_right");
            }
            Some(2) => {
                set.insert("hat_right");
            }
            Some(3) => {
                set.insert("hat_down");
                set.insert("hat_right");
            }
            Some(4) => {
                set.insert("hat_down");
            }
            Some(5) => {
                set.insert("hat_down");
                set.insert("hat_left");
            }
            Some(6) => {
                set.insert("hat_left");
            }
            Some(7) => {
                set.insert("hat_up");
                set.insert("hat_left");
            }
            _ => {}
        }
        set
    }

    fn crossed(&self, name: &str, value: f64) -> bool {
        if self.pressed.contains(name) {
            value >= self.deadzone * self.release_factor
        } else {
            value > self.deadzone
        }
    }

    fn set(&mut self, name: &str, down: bool) -> Vec<VirtualEvent> {
        let was_down = self.pressed.contains(name);
        if down == was_down {
            return Vec::new();
        }
        if down {
            self.pressed.insert(name.to_string());
        } else {
            self.pressed.remove(name);
        }
        vec![VirtualEvent {
            name: name.to_string(),
            pressed: down,
        }]
    }
}

/// Tracks cardinal D-pad state when a device reports individual directions or hat axes.
#[derive(Debug, Default, Clone)]
pub struct DpadState {
    pub up: bool,
    pub right: bool,
    pub down: bool,
    pub left: bool,
}

impl DpadState {
    pub fn set_hat_x(&mut self, value: i32) {
        self.left = value < 0;
        self.right = value > 0;
    }

    pub fn set_hat_y(&mut self, value: i32) {
        self.up = value < 0;
        self.down = value > 0;
    }

    pub fn direction(&self) -> Option<u8> {
        Mapper::hat_direction(self.up, self.right, self.down, self.left)
    }
}

/// Helper to build a sorted map of control IDs to shortcuts.
pub type KeymapEntries = BTreeMap<String, String>;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn button_deduplicates_transitions() {
        let mut mapper = Mapper::new(0.5);
        assert_eq!(
            mapper.handle(&InputEvent::NamedButton("south".into(), true)),
            vec![VirtualEvent {
                name: "south".into(),
                pressed: true
            }]
        );
        assert!(mapper
            .handle(&InputEvent::NamedButton("south".into(), true))
            .is_empty());
        assert_eq!(
            mapper.handle(&InputEvent::NamedButton("south".into(), false)),
            vec![VirtualEvent {
                name: "south".into(),
                pressed: false
            }]
        );
    }

    #[test]
    fn hat_diagonals_activate_two_directions() {
        let mut mapper = Mapper::new(0.5);
        let events = mapper.handle(&InputEvent::Hat(Some(1)));
        assert_eq!(events.len(), 2);
        assert!(mapper.pressed().contains("hat_up"));
        assert!(mapper.pressed().contains("hat_right"));

        let release = mapper.handle(&InputEvent::Hat(None));
        assert_eq!(release.len(), 2);
        assert!(mapper.pressed().is_empty());
    }

    #[test]
    fn axis_uses_hysteresis() {
        let mut mapper = Mapper::new(0.5);
        assert!(mapper.handle(&InputEvent::Axis("x".into(), 0.5)).is_empty());
        assert_eq!(
            mapper.handle(&InputEvent::Axis("x".into(), 0.55)),
            vec![VirtualEvent {
                name: "axis_x_pos".into(),
                pressed: true
            }]
        );
        // Stays pressed at deadzone * release_factor (0.40)
        assert!(mapper.handle(&InputEvent::Axis("x".into(), 0.41)).is_empty());
        assert!(mapper.pressed().contains("axis_x_pos"));
        // Releases below 0.40
        assert_eq!(
            mapper.handle(&InputEvent::Axis("x".into(), 0.35)),
            vec![VirtualEvent {
                name: "axis_x_pos".into(),
                pressed: false
            }]
        );
    }

    #[test]
    fn trigger_uses_deadzone() {
        let mut mapper = Mapper::new(0.5);
        assert!(mapper
            .handle(&InputEvent::Trigger("rt".into(), 0.49))
            .is_empty());
        assert_eq!(
            mapper.handle(&InputEvent::Trigger("rt".into(), 0.6)),
            vec![VirtualEvent {
                name: "rt".into(),
                pressed: true
            }]
        );
        let released = mapper.release_all();
        assert_eq!(
            released,
            vec![VirtualEvent {
                name: "rt".into(),
                pressed: false
            }]
        );
    }
}
