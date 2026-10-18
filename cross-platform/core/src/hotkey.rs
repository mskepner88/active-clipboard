use crate::model::{
    HotkeyConfig, KEY_ANSI_V, KEY_SPACE, MOD_COMMAND, MOD_CONTROL, MOD_OPTION, MOD_SHIFT,
};

#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub struct HotkeyConflict {
    pub system_shortcut: String,
    pub reason: String,
}

pub fn conflicts(hotkey: &HotkeyConfig) -> Vec<HotkeyConflict> {
    let mut found = Vec::new();
    if hotkey.carbon_modifiers == 0 {
        found.push(HotkeyConflict {
            system_shortcut: "unmodified key".to_string(),
            reason:
                "A global hotkey needs at least one modifier so it does not swallow normal typing."
                    .to_string(),
        });
    }
    for known in known_shortcuts() {
        if known.key_code == hotkey.key_code && known.modifiers == hotkey.carbon_modifiers {
            found.push(HotkeyConflict {
                system_shortcut: known.display.to_string(),
                reason: known.reason.to_string(),
            });
        }
    }
    found
}

struct KnownShortcut {
    key_code: u32,
    modifiers: u32,
    display: &'static str,
    reason: &'static str,
}

fn known_shortcuts() -> [KnownShortcut; 5] {
    [
        KnownShortcut {
            key_code: KEY_SPACE,
            modifiers: MOD_COMMAND,
            display: "⌘Space",
            reason: "Spotlight",
        },
        KnownShortcut {
            key_code: KEY_SPACE,
            modifiers: MOD_COMMAND | MOD_OPTION,
            display: "⌘⌥Space",
            reason: "Finder search window",
        },
        KnownShortcut {
            key_code: KEY_SPACE,
            modifiers: MOD_COMMAND | MOD_CONTROL,
            display: "⌘⌃Space",
            reason: "Character Viewer",
        },
        KnownShortcut {
            key_code: KEY_SPACE,
            modifiers: MOD_CONTROL,
            display: "⌃Space",
            reason: "Select the previous input source",
        },
        KnownShortcut {
            key_code: KEY_ANSI_V,
            modifiers: MOD_COMMAND | MOD_SHIFT,
            display: "⌘⇧V",
            reason: "Paste and Match Style in many apps",
        },
    ]
}
