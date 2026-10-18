mod commands;
mod hotkeys;
mod platform;

use std::thread;
use std::time::Duration;

use active_clipboard_core::{clip_hash, AppStore, Brand, ClipDraft};
use chrono::Utc;
use tauri::menu::{Menu, MenuItem, PredefinedMenuItem};
use tauri::tray::{TrayIconBuilder, TrayIconEvent};
use tauri::{AppHandle, Emitter, Manager, RunEvent};
use tauri_plugin_global_shortcut::ShortcutState;

pub struct AppState {
    pub store: std::sync::Mutex<AppStore>,
    pub suppress: platform::Suppress,
    pub status: std::sync::Mutex<String>,
}

pub fn run() {
    tauri::Builder::default()
        .plugin(
            tauri_plugin_global_shortcut::Builder::new()
                .with_handler(|app, _shortcut, event| {
                    if event.state == ShortcutState::Pressed {
                        toggle_main(app);
                    }
                })
                .build(),
        )
        .setup(|app| {
            let store = open_store();
            let _ = store.seed_sample_snippet_if_empty(Utc::now());
            let mut settings = store.load_settings();
            if settings.first_launch_at.is_none() {
                settings.first_launch_at = Some(Utc::now());
                let _ = store.save_settings(&settings);
            }
            if settings.launch_at_login {
                let _ = platform::apply_launch_at_login(true);
            }
            let hotkey = settings.hotkey.clone();
            app.manage(AppState {
                store: std::sync::Mutex::new(store),
                suppress: std::sync::Mutex::new(Vec::new()),
                status: std::sync::Mutex::new(String::new()),
            });
            if let Ok(shortcut) = hotkeys::shortcut_from_hotkey(&hotkey) {
                let registered = commands::register_shortcut(app.handle(), shortcut);
                if !registered {
                    if let Some(state) = app.try_state::<AppState>() {
                        if let Ok(mut status) = state.status.lock() {
                            *status = "The global hotkey could not be registered. Open the panel from the tray.".into();
                        }
                    }
                }
            }
            build_tray(app.handle())?;
            spawn_watcher(app.handle().clone());
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            commands::api::snapshot,
            commands::api::paste_clip,
            commands::api::pin_clip,
            commands::api::delete_clip,
            commands::api::promote_clip,
            commands::api::save_snippet,
            commands::api::delete_snippet,
            commands::api::paste_snippet,
            commands::api::preview_pack,
            commands::api::save_pack,
            commands::api::delete_pack,
            commands::api::paste_pack,
            commands::api::update_settings,
            commands::api::set_hotkey,
            commands::api::dismiss_nudge,
            commands::api::open_coffee,
            commands::api::open_also,
        ])
        .build(tauri::generate_context!())
        .expect("error while building Active Clipboard")
        .run(|app, event| {
            if let RunEvent::ExitRequested { api, code, .. } = event {
                if code.is_none() {
                    api.prevent_exit();
                    if let Some(window) = app.get_webview_window("main") {
                        let _ = window.hide();
                    }
                }
            }
        });
}

fn open_store() -> AppStore {
    let root = AppStore::default_root();
    if let Ok(store) = AppStore::open(&root) {
        return store;
    }
    let fallback = std::env::temp_dir().join("ActiveClipboard");
    AppStore::open(fallback).expect("clipboard storage")
}

fn build_tray(app: &AppHandle) -> tauri::Result<()> {
    let menu = tray_menu(app)?;
    let mut builder = TrayIconBuilder::with_id("tray")
        .tooltip("Active Clipboard")
        .menu(&menu)
        .show_menu_on_left_click(true)
        .on_menu_event(|app, event| handle_menu(app, event.id.as_ref()))
        .on_tray_icon_event(|tray, event| {
            if let TrayIconEvent::Click {
                button,
                button_state,
                ..
            } = event
            {
                let tauri::tray::MouseButton::Left = button else {
                    return;
                };
                if button_state != tauri::tray::MouseButtonState::Up {
                    return;
                }
                toggle_main(tray.app_handle());
            }
        });
    if let Some(icon) = app.default_window_icon() {
        builder = builder.icon(icon.clone());
    }
    builder.build(app)?;
    Ok(())
}

pub fn rebuild_tray(app: &AppHandle) {
    let Ok(menu) = tray_menu(app) else {
        return;
    };
    if let Some(tray) = app.tray_by_id("tray") {
        let _ = tray.set_menu(Some(menu));
    }
}

fn tray_menu(app: &AppHandle) -> tauri::Result<Menu<tauri::Wry>> {
    let state = app.state::<AppState>();
    let settings = state.store.lock().expect("store").load_settings();
    let now = Utc::now();
    let nudge = active_clipboard_core::nudge_eligible(
        settings.successful_paste_count,
        settings.first_launch_at,
        now,
        settings.coffee_nudge_dismissed_forever,
    );
    let chord = hotkeys::chord_label(&settings.hotkey);
    drop(settings);
    let clips = commands::recent_menu_clips(&state);

    let menu = Menu::new(app)?;
    let open = MenuItem::with_id(app, "open", format!("Open ({chord})"), true, None::<&str>)?;
    menu.append(&open)?;
    menu.append(&PredefinedMenuItem::separator(app)?)?;

    if clips.is_empty() {
        menu.append(&MenuItem::with_id(
            app,
            "empty",
            "History is empty",
            false,
            None::<&str>,
        )?)?;
    } else {
        for (id, title) in &clips {
            let title = squash(title, 80);
            menu.append(&MenuItem::with_id(
                app,
                format!("clip:{id}"),
                title,
                true,
                None::<&str>,
            )?)?;
        }
    }

    if nudge {
        menu.append(&PredefinedMenuItem::separator(app)?)?;
        menu.append(&MenuItem::with_id(
            app,
            "nudge-message",
            squash(Brand::NUDGE_MESSAGE, 90),
            false,
            None::<&str>,
        )?)?;
        menu.append(&MenuItem::with_id(
            app,
            "nudge-buy",
            Brand::NUDGE_BUY,
            true,
            None::<&str>,
        )?)?;
        menu.append(&MenuItem::with_id(
            app,
            "nudge-dismiss",
            Brand::NUDGE_DISMISS,
            true,
            None::<&str>,
        )?)?;
    }

    menu.append(&PredefinedMenuItem::separator(app)?)?;
    menu.append(&MenuItem::with_id(
        app,
        "coffee",
        Brand::BUY_ME_A_COFFEE_MENU_TITLE,
        true,
        None::<&str>,
    )?)?;
    menu.append(&MenuItem::with_id(
        app,
        "also",
        Brand::ALSO_FROM_MENU_TITLE,
        true,
        None::<&str>,
    )?)?;
    menu.append(&MenuItem::with_id(
        app,
        "settings",
        "Settings",
        true,
        None::<&str>,
    )?)?;
    menu.append(&MenuItem::with_id(app, "quit", "Quit", true, None::<&str>)?)?;
    Ok(menu)
}

fn handle_menu(app: &AppHandle, id: &str) {
    let state = app.state::<AppState>();
    if let Some(clip_id) = id.strip_prefix("clip:") {
        let _ = commands::paste_clip(
            app,
            &state,
            commands::PasteRequest {
                id: clip_id.to_string(),
                transform: None,
            },
        );
        rebuild_tray(app);
        return;
    }
    match id {
        "open" => show_main(app, None),
        "settings" => show_main(app, Some("settings")),
        "coffee" | "nudge-buy" => {
            let _ = commands::open_coffee(&state);
            rebuild_tray(app);
            let _ = app.emit("history-changed", ());
        }
        "nudge-dismiss" => {
            let _ = commands::dismiss_nudge(&state);
            rebuild_tray(app);
            let _ = app.emit("history-changed", ());
        }
        "also" => {
            let _ = commands::open_also();
        }
        "quit" => app.exit(0),
        _ => {}
    }
}

fn show_main(app: &AppHandle, tab: Option<&str>) {
    if let Some(window) = app.get_webview_window("main") {
        let _ = window.show();
        let _ = window.unminimize();
        let _ = window.set_focus();
    }
    if let Some(tab) = tab {
        let _ = app.emit("show-tab", tab);
    }
    let _ = app.emit("history-changed", ());
}

fn toggle_main(app: &AppHandle) {
    let Some(window) = app.get_webview_window("main") else {
        return;
    };
    if window.is_visible().unwrap_or(false) {
        let _ = window.hide();
    } else {
        show_main(app, None);
    }
}

fn spawn_watcher(app: AppHandle) {
    thread::spawn(move || {
        let mut last = String::new();
        loop {
            thread::sleep(Duration::from_millis(450));
            let Some(draft) = capture_draft() else {
                continue;
            };
            let signature = clip_hash(
                draft.plain_text.as_deref(),
                draft.image_data.as_deref(),
                &draft.file_paths,
            );
            let state = app.state::<AppState>();
            if signature == last || platform::is_suppressed(&state.suppress, &signature) {
                continue;
            }
            last = signature;
            match commands::ingest_draft(&state, draft) {
                Ok(true) => {
                    rebuild_tray(&app);
                    let _ = app.emit("history-changed", ());
                }
                Ok(false) => {}
                Err(error) => {
                    if let Ok(mut status) = state.status.lock() {
                        *status = error;
                    }
                }
            }
        }
    });
}

fn capture_draft() -> Option<ClipDraft> {
    let mut clipboard = arboard::Clipboard::new().ok()?;
    let text = clipboard.get_text().ok().filter(|value| !value.is_empty());
    let image = clipboard.get_image().ok();
    let image_data = image.and_then(|image| {
        let expected = image.width.saturating_mul(image.height).saturating_mul(4);
        if image.bytes.len() != expected || image.width == 0 || image.height == 0 {
            return None;
        }
        platform::encode_png(image.width as u32, image.height as u32, &image.bytes).ok()
    });
    if text.is_none() && image_data.is_none() {
        return None;
    }
    let file_paths = text.as_deref().map(platform::file_uris).unwrap_or_default();
    let plain_text = if file_paths.is_empty() { text } else { None };
    Some(ClipDraft {
        plain_text,
        html: None,
        url_string: None,
        image_data,
        file_paths,
        pasteboard_types: Vec::new(),
        source_app_name: platform::foreground_app(),
        source_bundle_id: None,
    })
}

fn squash(text: &str, max: usize) -> String {
    let one_line = text.replace(['\n', '\r'], " ");
    let mut chars = one_line.chars();
    let clipped: String = chars.by_ref().take(max).collect();
    if chars.next().is_some() {
        format!("{clipped}…")
    } else {
        clipped
    }
}
