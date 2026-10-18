use active_clipboard_core::{
    HotkeyConfig, KEY_SPACE, MOD_COMMAND, MOD_CONTROL, MOD_OPTION, MOD_SHIFT,
};
use tauri_plugin_global_shortcut::{Code, Modifiers, Shortcut};

struct KeyMap {
    carbon: u32,
    code: Code,
    label: &'static str,
    dom: &'static [&'static str],
}

fn keys() -> &'static [KeyMap] {
    &[
        KeyMap {
            carbon: 0,
            code: Code::KeyA,
            label: "A",
            dom: &["KeyA", "a", "A"],
        },
        KeyMap {
            carbon: 11,
            code: Code::KeyB,
            label: "B",
            dom: &["KeyB", "b", "B"],
        },
        KeyMap {
            carbon: 8,
            code: Code::KeyC,
            label: "C",
            dom: &["KeyC", "c", "C"],
        },
        KeyMap {
            carbon: 2,
            code: Code::KeyD,
            label: "D",
            dom: &["KeyD", "d", "D"],
        },
        KeyMap {
            carbon: 14,
            code: Code::KeyE,
            label: "E",
            dom: &["KeyE", "e", "E"],
        },
        KeyMap {
            carbon: 3,
            code: Code::KeyF,
            label: "F",
            dom: &["KeyF", "f", "F"],
        },
        KeyMap {
            carbon: 5,
            code: Code::KeyG,
            label: "G",
            dom: &["KeyG", "g", "G"],
        },
        KeyMap {
            carbon: 4,
            code: Code::KeyH,
            label: "H",
            dom: &["KeyH", "h", "H"],
        },
        KeyMap {
            carbon: 34,
            code: Code::KeyI,
            label: "I",
            dom: &["KeyI", "i", "I"],
        },
        KeyMap {
            carbon: 38,
            code: Code::KeyJ,
            label: "J",
            dom: &["KeyJ", "j", "J"],
        },
        KeyMap {
            carbon: 40,
            code: Code::KeyK,
            label: "K",
            dom: &["KeyK", "k", "K"],
        },
        KeyMap {
            carbon: 37,
            code: Code::KeyL,
            label: "L",
            dom: &["KeyL", "l", "L"],
        },
        KeyMap {
            carbon: 46,
            code: Code::KeyM,
            label: "M",
            dom: &["KeyM", "m", "M"],
        },
        KeyMap {
            carbon: 45,
            code: Code::KeyN,
            label: "N",
            dom: &["KeyN", "n", "N"],
        },
        KeyMap {
            carbon: 31,
            code: Code::KeyO,
            label: "O",
            dom: &["KeyO", "o", "O"],
        },
        KeyMap {
            carbon: 35,
            code: Code::KeyP,
            label: "P",
            dom: &["KeyP", "p", "P"],
        },
        KeyMap {
            carbon: 12,
            code: Code::KeyQ,
            label: "Q",
            dom: &["KeyQ", "q", "Q"],
        },
        KeyMap {
            carbon: 15,
            code: Code::KeyR,
            label: "R",
            dom: &["KeyR", "r", "R"],
        },
        KeyMap {
            carbon: 1,
            code: Code::KeyS,
            label: "S",
            dom: &["KeyS", "s", "S"],
        },
        KeyMap {
            carbon: 17,
            code: Code::KeyT,
            label: "T",
            dom: &["KeyT", "t", "T"],
        },
        KeyMap {
            carbon: 32,
            code: Code::KeyU,
            label: "U",
            dom: &["KeyU", "u", "U"],
        },
        KeyMap {
            carbon: 9,
            code: Code::KeyV,
            label: "V",
            dom: &["KeyV", "v", "V"],
        },
        KeyMap {
            carbon: 13,
            code: Code::KeyW,
            label: "W",
            dom: &["KeyW", "w", "W"],
        },
        KeyMap {
            carbon: 7,
            code: Code::KeyX,
            label: "X",
            dom: &["KeyX", "x", "X"],
        },
        KeyMap {
            carbon: 16,
            code: Code::KeyY,
            label: "Y",
            dom: &["KeyY", "y", "Y"],
        },
        KeyMap {
            carbon: 6,
            code: Code::KeyZ,
            label: "Z",
            dom: &["KeyZ", "z", "Z"],
        },
        KeyMap {
            carbon: 18,
            code: Code::Digit1,
            label: "1",
            dom: &["Digit1", "1"],
        },
        KeyMap {
            carbon: 19,
            code: Code::Digit2,
            label: "2",
            dom: &["Digit2", "2"],
        },
        KeyMap {
            carbon: 20,
            code: Code::Digit3,
            label: "3",
            dom: &["Digit3", "3"],
        },
        KeyMap {
            carbon: 21,
            code: Code::Digit4,
            label: "4",
            dom: &["Digit4", "4"],
        },
        KeyMap {
            carbon: 23,
            code: Code::Digit5,
            label: "5",
            dom: &["Digit5", "5"],
        },
        KeyMap {
            carbon: 22,
            code: Code::Digit6,
            label: "6",
            dom: &["Digit6", "6"],
        },
        KeyMap {
            carbon: 26,
            code: Code::Digit7,
            label: "7",
            dom: &["Digit7", "7"],
        },
        KeyMap {
            carbon: 28,
            code: Code::Digit8,
            label: "8",
            dom: &["Digit8", "8"],
        },
        KeyMap {
            carbon: 25,
            code: Code::Digit9,
            label: "9",
            dom: &["Digit9", "9"],
        },
        KeyMap {
            carbon: 29,
            code: Code::Digit0,
            label: "0",
            dom: &["Digit0", "0"],
        },
        KeyMap {
            carbon: KEY_SPACE,
            code: Code::Space,
            label: "Space",
            dom: &["Space", " "],
        },
    ]
}

pub fn chord_label(config: &HotkeyConfig) -> String {
    let mut parts = Vec::new();
    let mods = config.carbon_modifiers;
    if mods & MOD_CONTROL != 0 {
        parts.push("Ctrl");
    }
    if mods & MOD_OPTION != 0 {
        parts.push("Alt");
    }
    if mods & MOD_SHIFT != 0 {
        parts.push("Shift");
    }
    if mods & MOD_COMMAND != 0 {
        parts.push(if cfg!(windows) { "Win" } else { "Super" });
    }
    let key = keys()
        .iter()
        .find(|item| item.carbon == config.key_code)
        .map(|item| item.label)
        .unwrap_or("?");
    parts.push(key);
    parts.join("+")
}

pub fn config_from_dom(code: &str, modifiers: &[String]) -> Result<HotkeyConfig, String> {
    let key = keys()
        .iter()
        .find(|item| item.dom.iter().any(|name| name.eq_ignore_ascii_case(code)))
        .ok_or_else(|| format!("That key ({code}) is not in the shortcut map yet."))?;
    let mut carbon = 0u32;
    for modifier in modifiers {
        carbon |= match modifier.to_ascii_lowercase().as_str() {
            "control" | "ctrl" => MOD_CONTROL,
            "shift" => MOD_SHIFT,
            "alt" | "option" => MOD_OPTION,
            "meta" | "super" | "win" | "command" => MOD_COMMAND,
            other => return Err(format!("Unknown modifier {other}.")),
        };
    }
    if carbon == 0 {
        return Err("A global hotkey needs at least one modifier.".into());
    }
    Ok(HotkeyConfig {
        key_code: key.carbon,
        carbon_modifiers: carbon,
        display: String::new(),
    })
}

pub fn shortcut_from_hotkey(config: &HotkeyConfig) -> Result<Shortcut, String> {
    let key = keys()
        .iter()
        .find(|item| item.carbon == config.key_code)
        .ok_or("The saved hotkey uses a key this build cannot register.")?;
    let mut modifiers = Modifiers::empty();
    if config.carbon_modifiers & MOD_CONTROL != 0 {
        modifiers |= Modifiers::CONTROL;
    }
    if config.carbon_modifiers & MOD_SHIFT != 0 {
        modifiers |= Modifiers::SHIFT;
    }
    if config.carbon_modifiers & MOD_OPTION != 0 {
        modifiers |= Modifiers::ALT;
    }
    if config.carbon_modifiers & MOD_COMMAND != 0 {
        modifiers |= Modifiers::SUPER;
    }
    if modifiers.is_empty() {
        return Err("A global hotkey needs at least one modifier.".into());
    }
    Ok(Shortcut::new(Some(modifiers), key.code))
}

pub fn extra_warning(config: &HotkeyConfig) -> Option<String> {
    if cfg!(windows) && config.key_code == 9 && config.carbon_modifiers == MOD_COMMAND {
        return Some("Win+V is the Windows clipboard history shortcut.".into());
    }
    None
}
