use std::fmt;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Modifier {
    Cmd,
    Shift,
    Ctrl,
    Opt,
    Fn,
}

impl Modifier {
    pub const ALL: [Modifier; 5] = [
        Modifier::Cmd,
        Modifier::Shift,
        Modifier::Ctrl,
        Modifier::Opt,
        Modifier::Fn,
    ];

    pub fn canonical_name(self) -> &'static str {
        match self {
            Modifier::Cmd => "cmd",
            Modifier::Shift => "shift",
            Modifier::Ctrl => "ctrl",
            Modifier::Opt => "opt",
            Modifier::Fn => "fn",
        }
    }

    pub fn parse(token: &str) -> Option<Self> {
        match token {
            "cmd" | "command" | "super" | "meta" | "win" => Some(Modifier::Cmd),
            "shift" => Some(Modifier::Shift),
            "ctrl" | "control" => Some(Modifier::Ctrl),
            "opt" | "option" | "alt" => Some(Modifier::Opt),
            "fn" => Some(Modifier::Fn),
            _ => None,
        }
    }

    /// Linux evdev keycode (`KEY_*` from `<linux/input-event-codes.h>`).
    pub fn linux_key_code(self) -> u16 {
        match self {
            Modifier::Cmd => 125,   // KEY_LEFTMETA (Super on Ubuntu)
            Modifier::Shift => 42,  // KEY_LEFTSHIFT
            Modifier::Ctrl => 29,   // KEY_LEFTCTRL
            Modifier::Opt => 56,    // KEY_LEFTALT
            Modifier::Fn => 464,    // KEY_FN
        }
    }

    /// macOS Carbon `kVK_*` virtual key code.
    pub fn macos_key_code(self) -> u16 {
        match self {
            Modifier::Cmd => 0x37,
            Modifier::Shift => 0x38,
            Modifier::Ctrl => 0x3B,
            Modifier::Opt => 0x3A,
            Modifier::Fn => 0x3F,
        }
    }

    /// macOS `CGEventFlags` bitmask.
    pub fn macos_event_flag(self) -> u64 {
        match self {
            Modifier::Cmd => 1 << 20,   // kCGEventFlagMaskCommand
            Modifier::Shift => 1 << 17, // kCGEventFlagMaskShift
            Modifier::Ctrl => 1 << 18,  // kCGEventFlagMaskControl
            Modifier::Opt => 1 << 19,   // kCGEventFlagMaskAlternate
            Modifier::Fn => 1 << 23,    // kCGEventFlagMaskSecondaryFn
        }
    }
}

/// Platform-independent key identifier mapped to both Linux evdev `KEY_*` and macOS `kVK_*`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct KeySpec {
    pub canonical: &'static str,
    pub linux_code: u16,
    pub macos_code: u16,
}

/// A parsed keyboard shortcut.
/// For a modifier-only shortcut like `"shift"`, `modifiers` is empty and `primary` is `KeyTarget::Modifier(Shift)`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum KeyTarget {
    Key(KeySpec),
    Modifier(Modifier),
}

impl KeyTarget {
    pub fn linux_key_code(&self) -> u16 {
        match self {
            KeyTarget::Key(k) => k.linux_code,
            KeyTarget::Modifier(m) => m.linux_key_code(),
        }
    }

    pub fn macos_key_code(&self) -> u16 {
        match self {
            KeyTarget::Key(k) => k.macos_code,
            KeyTarget::Modifier(m) => m.macos_key_code(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Shortcut {
    pub primary: KeyTarget,
    pub modifiers: Vec<Modifier>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ShortcutError {
    Empty,
    UnknownKey(String),
    MultipleKeys(String),
}

impl fmt::Display for ShortcutError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            ShortcutError::Empty => write!(f, "empty shortcut"),
            ShortcutError::UnknownKey(k) => write!(f, "unknown key '{k}'"),
            ShortcutError::MultipleKeys(s) => {
                write!(f, "more than one non-modifier key in '{s}'")
            }
        }
    }
}

impl std::error::Error for ShortcutError {}

/// Every supported non-modifier key with canonical name, Linux evdev `KEY_*` code, and macOS `kVK_*` code.
pub const KEY_TABLE: &[(&str, KeySpec)] = &[
    // Letters (Linux input-event-codes.h + macOS Carbon HIToolbox)
    ("a", KeySpec { canonical: "a", linux_code: 30, macos_code: 0x00 }),
    ("b", KeySpec { canonical: "b", linux_code: 48, macos_code: 0x0B }),
    ("c", KeySpec { canonical: "c", linux_code: 46, macos_code: 0x08 }),
    ("d", KeySpec { canonical: "d", linux_code: 32, macos_code: 0x02 }),
    ("e", KeySpec { canonical: "e", linux_code: 18, macos_code: 0x0E }),
    ("f", KeySpec { canonical: "f", linux_code: 33, macos_code: 0x03 }),
    ("g", KeySpec { canonical: "g", linux_code: 34, macos_code: 0x05 }),
    ("h", KeySpec { canonical: "h", linux_code: 35, macos_code: 0x04 }),
    ("i", KeySpec { canonical: "i", linux_code: 23, macos_code: 0x22 }),
    ("j", KeySpec { canonical: "j", linux_code: 36, macos_code: 0x26 }),
    ("k", KeySpec { canonical: "k", linux_code: 37, macos_code: 0x28 }),
    ("l", KeySpec { canonical: "l", linux_code: 38, macos_code: 0x25 }),
    ("m", KeySpec { canonical: "m", linux_code: 50, macos_code: 0x2E }),
    ("n", KeySpec { canonical: "n", linux_code: 49, macos_code: 0x2D }),
    ("o", KeySpec { canonical: "o", linux_code: 24, macos_code: 0x1F }),
    ("p", KeySpec { canonical: "p", linux_code: 25, macos_code: 0x23 }),
    ("q", KeySpec { canonical: "q", linux_code: 16, macos_code: 0x0C }),
    ("r", KeySpec { canonical: "r", linux_code: 19, macos_code: 0x0F }),
    ("s", KeySpec { canonical: "s", linux_code: 31, macos_code: 0x01 }),
    ("t", KeySpec { canonical: "t", linux_code: 20, macos_code: 0x11 }),
    ("u", KeySpec { canonical: "u", linux_code: 22, macos_code: 0x20 }),
    ("v", KeySpec { canonical: "v", linux_code: 47, macos_code: 0x09 }),
    ("w", KeySpec { canonical: "w", linux_code: 17, macos_code: 0x0D }),
    ("x", KeySpec { canonical: "x", linux_code: 45, macos_code: 0x07 }),
    ("y", KeySpec { canonical: "y", linux_code: 21, macos_code: 0x10 }),
    ("z", KeySpec { canonical: "z", linux_code: 44, macos_code: 0x06 }),
    // Digits
    ("0", KeySpec { canonical: "0", linux_code: 11, macos_code: 0x1D }),
    ("1", KeySpec { canonical: "1", linux_code: 2, macos_code: 0x12 }),
    ("2", KeySpec { canonical: "2", linux_code: 3, macos_code: 0x13 }),
    ("3", KeySpec { canonical: "3", linux_code: 4, macos_code: 0x14 }),
    ("4", KeySpec { canonical: "4", linux_code: 5, macos_code: 0x15 }),
    ("5", KeySpec { canonical: "5", linux_code: 6, macos_code: 0x17 }),
    ("6", KeySpec { canonical: "6", linux_code: 7, macos_code: 0x16 }),
    ("7", KeySpec { canonical: "7", linux_code: 8, macos_code: 0x1A }),
    ("8", KeySpec { canonical: "8", linux_code: 9, macos_code: 0x1C }),
    ("9", KeySpec { canonical: "9", linux_code: 10, macos_code: 0x19 }),
    // Whitespace & editing
    ("space", KeySpec { canonical: "space", linux_code: 57, macos_code: 0x31 }),
    ("return", KeySpec { canonical: "return", linux_code: 28, macos_code: 0x24 }),
    ("enter", KeySpec { canonical: "return", linux_code: 28, macos_code: 0x24 }),
    ("tab", KeySpec { canonical: "tab", linux_code: 15, macos_code: 0x30 }),
    ("esc", KeySpec { canonical: "esc", linux_code: 1, macos_code: 0x35 }),
    ("escape", KeySpec { canonical: "esc", linux_code: 1, macos_code: 0x35 }),
    ("delete", KeySpec { canonical: "delete", linux_code: 14, macos_code: 0x33 }),
    ("backspace", KeySpec { canonical: "delete", linux_code: 14, macos_code: 0x33 }),
    ("forwarddelete", KeySpec { canonical: "forwarddelete", linux_code: 111, macos_code: 0x75 }),
    // Navigation
    ("left", KeySpec { canonical: "left", linux_code: 105, macos_code: 0x7B }),
    ("right", KeySpec { canonical: "right", linux_code: 106, macos_code: 0x7C }),
    ("up", KeySpec { canonical: "up", linux_code: 103, macos_code: 0x7E }),
    ("down", KeySpec { canonical: "down", linux_code: 108, macos_code: 0x7D }),
    ("home", KeySpec { canonical: "home", linux_code: 102, macos_code: 0x73 }),
    ("end", KeySpec { canonical: "end", linux_code: 107, macos_code: 0x77 }),
    ("pageup", KeySpec { canonical: "pageup", linux_code: 104, macos_code: 0x74 }),
    ("pagedown", KeySpec { canonical: "pagedown", linux_code: 109, macos_code: 0x79 }),
    // Function keys
    ("f1", KeySpec { canonical: "f1", linux_code: 59, macos_code: 0x7A }),
    ("f2", KeySpec { canonical: "f2", linux_code: 60, macos_code: 0x78 }),
    ("f3", KeySpec { canonical: "f3", linux_code: 61, macos_code: 0x63 }),
    ("f4", KeySpec { canonical: "f4", linux_code: 62, macos_code: 0x76 }),
    ("f5", KeySpec { canonical: "f5", linux_code: 63, macos_code: 0x60 }),
    ("f6", KeySpec { canonical: "f6", linux_code: 64, macos_code: 0x61 }),
    ("f7", KeySpec { canonical: "f7", linux_code: 65, macos_code: 0x62 }),
    ("f8", KeySpec { canonical: "f8", linux_code: 66, macos_code: 0x64 }),
    ("f9", KeySpec { canonical: "f9", linux_code: 67, macos_code: 0x65 }),
    ("f10", KeySpec { canonical: "f10", linux_code: 68, macos_code: 0x6D }),
    ("f11", KeySpec { canonical: "f11", linux_code: 87, macos_code: 0x67 }),
    ("f12", KeySpec { canonical: "f12", linux_code: 88, macos_code: 0x6F }),
    // Punctuation
    ("minus", KeySpec { canonical: "minus", linux_code: 12, macos_code: 0x1B }),
    ("equal", KeySpec { canonical: "equal", linux_code: 13, macos_code: 0x18 }),
    ("leftbracket", KeySpec { canonical: "leftbracket", linux_code: 26, macos_code: 0x21 }),
    ("rightbracket", KeySpec { canonical: "rightbracket", linux_code: 27, macos_code: 0x1E }),
    ("semicolon", KeySpec { canonical: "semicolon", linux_code: 39, macos_code: 0x29 }),
    ("quote", KeySpec { canonical: "quote", linux_code: 40, macos_code: 0x27 }),
    ("comma", KeySpec { canonical: "comma", linux_code: 51, macos_code: 0x2B }),
    ("period", KeySpec { canonical: "period", linux_code: 52, macos_code: 0x2F }),
    ("slash", KeySpec { canonical: "slash", linux_code: 53, macos_code: 0x2C }),
    ("backslash", KeySpec { canonical: "backslash", linux_code: 43, macos_code: 0x2A }),
    ("grave", KeySpec { canonical: "grave", linux_code: 41, macos_code: 0x32 }),
];

pub fn lookup_key(name: &str) -> Option<KeySpec> {
    KEY_TABLE
        .iter()
        .find(|(k, _)| *k == name)
        .map(|(_, spec)| *spec)
}

/// Parses strings like `cmd+shift+4`, `ctrl+left`, `super+tab`, or `space` (case-insensitive).
pub fn parse_shortcut(input: &str) -> Result<Shortcut, ShortcutError> {
    let lower = input.to_lowercase();
    let parts: Vec<&str> = lower.split('+').map(str::trim).collect();
    if parts.is_empty() || parts.iter().any(|p| p.is_empty()) {
        return Err(ShortcutError::Empty);
    }

    let mut modifiers = Vec::new();
    let mut key: Option<KeySpec> = None;

    for part in parts {
        if let Some(m) = Modifier::parse(part) {
            if !modifiers.contains(&m) {
                modifiers.push(m);
            }
        } else if let Some(spec) = lookup_key(part) {
            if key.is_some() {
                return Err(ShortcutError::MultipleKeys(input.to_string()));
            }
            key = Some(spec);
        } else {
            return Err(ShortcutError::UnknownKey(part.to_string()));
        }
    }

    if let Some(spec) = key {
        Ok(Shortcut {
            primary: KeyTarget::Key(spec),
            modifiers,
        })
    } else {
        let last = modifiers.pop().ok_or(ShortcutError::Empty)?;
        Ok(Shortcut {
            primary: KeyTarget::Modifier(last),
            modifiers,
        })
    }
}

/// Returns every distinct Linux `KEY_*` code that can be emitted by `Shortcut`.
pub fn all_linux_key_codes() -> Vec<u16> {
    let mut codes: Vec<u16> = Modifier::ALL
        .iter()
        .map(|m| m.linux_key_code())
        .chain(KEY_TABLE.iter().map(|(_, spec)| spec.linux_code))
        .collect();
    codes.sort_unstable();
    codes.dedup();
    codes
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_valid_shortcuts() {
        let sc = parse_shortcut("cmd+shift+4").unwrap();
        assert_eq!(sc.modifiers, vec![Modifier::Cmd, Modifier::Shift]);
        assert_eq!(sc.primary.linux_key_code(), 5); // KEY_4

        let sc2 = parse_shortcut("Super+Tab").unwrap();
        assert_eq!(sc2.modifiers, vec![Modifier::Cmd]);
        assert_eq!(sc2.primary.linux_key_code(), 15); // KEY_TAB

        let sc3 = parse_shortcut("shift").unwrap();
        assert!(sc3.modifiers.is_empty());
        assert_eq!(sc3.primary, KeyTarget::Modifier(Modifier::Shift));
    }

    #[test]
    fn rejects_invalid_shortcuts() {
        assert_eq!(parse_shortcut(""), Err(ShortcutError::Empty));
        assert_eq!(parse_shortcut("cmd+"), Err(ShortcutError::Empty));
        assert_eq!(
            parse_shortcut("cmd+unknown"),
            Err(ShortcutError::UnknownKey("unknown".into()))
        );
        assert_eq!(
            parse_shortcut("a+b"),
            Err(ShortcutError::MultipleKeys("a+b".into()))
        );
    }
}
