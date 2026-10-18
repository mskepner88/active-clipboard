#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

fn main() {
    active_clipboard_app::run();
}
