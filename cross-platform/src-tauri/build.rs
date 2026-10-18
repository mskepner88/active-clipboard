fn main() {
    tauri_build::try_build(tauri_build::Attributes::new().app_manifest(
        tauri_build::AppManifest::new().commands(&[
            "snapshot",
            "paste_clip",
            "pin_clip",
            "delete_clip",
            "promote_clip",
            "save_snippet",
            "delete_snippet",
            "paste_snippet",
            "preview_pack",
            "save_pack",
            "delete_pack",
            "paste_pack",
            "update_settings",
            "set_hotkey",
            "dismiss_nudge",
            "open_coffee",
            "open_also",
        ]),
    ))
    .expect("failed to build the Active Clipboard shell");
}
