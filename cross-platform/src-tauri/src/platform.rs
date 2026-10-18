use std::fs;
use std::path::PathBuf;
use std::process::Command;
use std::thread;
use std::time::Duration;

use serde::Serialize;

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PlatformInfo {
    pub os: &'static str,
    pub session: String,
    pub hotkey_note: String,
    pub clipboard_note: String,
    pub paste_note: String,
}

pub fn info() -> PlatformInfo {
    if cfg!(windows) {
        return PlatformInfo {
            os: "windows",
            session: "windows".into(),
            hotkey_note: "The global hotkey uses the Win32 hotkey table. Win+V stays the system clipboard history. A shortcut the OS already owns will not register.".into(),
            clipboard_note: "Text and images are watched. File copies are stored when Windows exposes them as paths or file:// URIs. Password-manager concealed flags from macOS do not exist here, so the app-name denylist and secret heuristics are the guards.".into(),
            paste_note: "Paste-back hides this window and sends Ctrl+V. If that misses, the clip stays on the clipboard and the toast says to press Ctrl+V. Restoring the previous clipboard waits about half a second.".into(),
        };
    }
    let wayland = std::env::var_os("WAYLAND_DISPLAY").is_some();
    let x11 = std::env::var_os("DISPLAY").is_some();
    if wayland && !x11 {
        PlatformInfo {
            os: "linux",
            session: "wayland".into(),
            hotkey_note: "A pure Wayland session does not give ordinary apps a reliable global hotkey. Open Active Clipboard from the tray icon. Some desktops can bind a shortcut to the app in their own settings.".into(),
            clipboard_note: "Wayland often lets another app read the clipboard only while it is focused, unless the compositor offers the wlr-data-control protocol. Copies made in other apps can be missed. There is no macOS concealed-pasteboard flag here.".into(),
            paste_note: "Wayland blocks synthetic Ctrl+V from this app. Choosing a clip copies it. Paste it yourself with Ctrl+V.".into(),
        }
    } else if x11 {
        PlatformInfo {
            os: "linux",
            session: if wayland { "x11-on-wayland".into() } else { "x11".into() },
            hotkey_note: "The global hotkey is grabbed through X11. On a Wayland desktop that only works for XWayland, and the compositor can still keep the chord. If the hotkey never fires, open the panel from the tray.".into(),
            clipboard_note: "Text and images are watched over X11. File copies are stored when they arrive as plain paths or file:// URIs. The macOS concealed pasteboard types are not sent by Linux apps, so denylist names and secret heuristics are the guards.".into(),
            paste_note: "Paste-back hides this window and sends Ctrl+V through X11. On Wayland that reaches XWayland apps only. If it misses, the toast says to press Ctrl+V.".into(),
        }
    } else {
        PlatformInfo {
            os: "linux",
            session: "unknown".into(),
            hotkey_note: "No DISPLAY or WAYLAND_DISPLAY is set. A global hotkey and the tray need a graphical session.".into(),
            clipboard_note: "Clipboard access needs a running desktop session.".into(),
            paste_note: "Paste-back needs a graphical session. The clip is copied so you can paste it yourself.".into(),
        }
    }
}

pub fn can_synthesize_paste() -> bool {
    if cfg!(windows) {
        return true;
    }
    std::env::var_os("DISPLAY").is_some()
}

pub fn foreground_app() -> Option<String> {
    #[cfg(windows)]
    {
        return foreground_windows();
    }
    #[cfg(not(windows))]
    {
        foreground_linux()
    }
}

#[cfg(windows)]
fn foreground_windows() -> Option<String> {
    use std::ffi::OsString;
    use std::os::windows::ffi::OsStringExt;
    use windows_sys::Win32::Foundation::CloseHandle;
    use windows_sys::Win32::System::Threading::{
        OpenProcess, QueryFullProcessImageNameW, PROCESS_QUERY_LIMITED_INFORMATION,
    };
    use windows_sys::Win32::UI::WindowsAndMessaging::{
        GetForegroundWindow, GetWindowThreadProcessId,
    };

    unsafe {
        let hwnd = GetForegroundWindow();
        if hwnd.is_null() {
            return None;
        }
        let mut pid = 0u32;
        GetWindowThreadProcessId(hwnd, &mut pid);
        if pid == 0 {
            return None;
        }
        let handle = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid);
        if handle.is_null() {
            return None;
        }
        let mut buffer = [0u16; 512];
        let mut length = buffer.len() as u32;
        let ok = QueryFullProcessImageNameW(handle, 0, buffer.as_mut_ptr(), &mut length);
        CloseHandle(handle);
        if ok == 0 {
            return None;
        }
        let path = OsString::from_wide(&buffer[..length as usize]);
        let text = path.to_string_lossy().to_string();
        let file = text.rsplit(['\\', '/']).next().unwrap_or(&text);
        Some(
            file.trim_end_matches(".exe")
                .trim_end_matches(".EXE")
                .to_string(),
        )
    }
}

#[cfg(not(windows))]
fn foreground_linux() -> Option<String> {
    if std::env::var_os("DISPLAY").is_none() {
        return None;
    }
    let output = Command::new("xdotool")
        .args(["getactivewindow", "getwindowpid"])
        .output()
        .ok()?;
    if !output.status.success() {
        return None;
    }
    let pid = String::from_utf8_lossy(&output.stdout)
        .trim()
        .parse::<u32>()
        .ok()?;
    let comm = fs::read_to_string(format!("/proc/{pid}/comm")).ok()?;
    let name = comm.trim();
    if name.is_empty() {
        None
    } else {
        Some(name.to_string())
    }
}

pub type Suppress = std::sync::Mutex<Vec<(String, std::time::Instant)>>;

pub fn remember(suppress: &Suppress, signature: &str) {
    if let Ok(mut slot) = suppress.lock() {
        let now = std::time::Instant::now();
        slot.retain(|(_, at)| now.duration_since(*at) < Duration::from_secs(3));
        slot.push((signature.to_string(), now));
        if slot.len() > 32 {
            let drop_count = slot.len() - 32;
            slot.drain(0..drop_count);
        }
    }
}

pub fn is_suppressed(suppress: &Suppress, signature: &str) -> bool {
    let Ok(slot) = suppress.lock() else {
        return false;
    };
    let now = std::time::Instant::now();
    slot.iter()
        .any(|(value, at)| value == signature && now.duration_since(*at) < Duration::from_secs(3))
}

pub fn deliver(text: &str, restore: bool, suppress: &Suppress) -> String {
    let previous = read_text();
    remember(suppress, &text_signature(text));
    if !write_text(text) {
        return "Could not write the clipboard.".into();
    }
    if !can_synthesize_paste() {
        return "Copied — press Ctrl+V".into();
    }
    thread::sleep(Duration::from_millis(80));
    if !send_ctrl_v() {
        return "Copied — press Ctrl+V".into();
    }
    if restore {
        if let Some(previous) = previous {
            remember(suppress, &text_signature(&previous));
            thread::spawn(move || {
                thread::sleep(Duration::from_millis(450));
                let _ = write_text(&previous);
            });
        }
    }
    "Pasted".into()
}

pub fn deliver_image(png: &[u8], restore: bool, suppress: &Suppress) -> String {
    let decoded = match decode_png(png) {
        Ok(image) => image,
        Err(error) => return error,
    };
    let previous = read_text();
    let signature = active_clipboard_core::sha256_hex(png);
    remember(suppress, &signature);
    if !write_image(decoded.width, decoded.height, &decoded.rgba) {
        return "Could not write the image to the clipboard.".into();
    }
    if !can_synthesize_paste() {
        return "Copied — press Ctrl+V".into();
    }
    thread::sleep(Duration::from_millis(80));
    if !send_ctrl_v() {
        return "Copied — press Ctrl+V".into();
    }
    if restore {
        if let Some(previous) = previous {
            remember(suppress, &text_signature(&previous));
            thread::spawn(move || {
                thread::sleep(Duration::from_millis(450));
                let _ = write_text(&previous);
            });
        }
    }
    "Pasted".into()
}

fn text_signature(text: &str) -> String {
    active_clipboard_core::clip_hash(Some(text), None, &[])
}

struct DecodedImage {
    width: usize,
    height: usize,
    rgba: Vec<u8>,
}

fn decode_png(bytes: &[u8]) -> Result<DecodedImage, String> {
    let decoder = png::Decoder::new(std::io::Cursor::new(bytes));
    let mut reader = decoder.read_info().map_err(|error| error.to_string())?;
    let mut buffer = vec![0; reader.output_buffer_size()];
    let frame = reader
        .next_frame(&mut buffer)
        .map_err(|error| error.to_string())?;
    let width = frame.width as usize;
    let height = frame.height as usize;
    buffer.truncate(frame.buffer_size());
    let rgba = match frame.color_type {
        png::ColorType::Rgba => buffer,
        png::ColorType::Rgb => {
            let mut expanded = Vec::with_capacity(width * height * 4);
            for pixel in buffer.chunks_exact(3) {
                expanded.extend_from_slice(&[pixel[0], pixel[1], pixel[2], 255]);
            }
            expanded
        }
        _ => {
            return Err(
                "This image clip is not an RGB PNG, so it cannot be pasted from this build.".into(),
            )
        }
    };
    if rgba.len() != width * height * 4 {
        return Err("The image clip could not be decoded.".into());
    }
    Ok(DecodedImage {
        width,
        height,
        rgba,
    })
}

fn write_image(width: usize, height: usize, rgba: &[u8]) -> bool {
    arboard::Clipboard::new()
        .and_then(|mut clipboard| {
            clipboard.set_image(arboard::ImageData {
                width,
                height,
                bytes: std::borrow::Cow::Borrowed(rgba),
            })
        })
        .is_ok()
}

fn read_text() -> Option<String> {
    let mut clipboard = arboard::Clipboard::new().ok()?;
    clipboard.get_text().ok()
}

fn write_text(text: &str) -> bool {
    arboard::Clipboard::new()
        .and_then(|mut clipboard| clipboard.set_text(text))
        .is_ok()
}

fn send_ctrl_v() -> bool {
    std::panic::catch_unwind(|| {
        use enigo::{Direction, Enigo, Key, Keyboard, Settings};
        let mut enigo = Enigo::new(&Settings::default()).expect("input");
        enigo.key(Key::Control, Direction::Press).ok();
        enigo.key(Key::Unicode('v'), Direction::Click).ok();
        enigo.key(Key::Control, Direction::Release).ok();
    })
    .is_ok()
}

pub fn open_url(url: &str) -> Result<(), String> {
    opener::open_browser(url).map_err(|error| error.to_string())
}

pub fn apply_launch_at_login(enabled: bool) -> Result<(), String> {
    #[cfg(windows)]
    {
        return windows_run_key(enabled);
    }
    #[cfg(not(windows))]
    {
        linux_autostart(enabled)
    }
}

#[cfg(not(windows))]
fn linux_autostart(enabled: bool) -> Result<(), String> {
    let dir = home().join(".config").join("autostart");
    fs::create_dir_all(&dir).map_err(|error| error.to_string())?;
    let path = dir.join("active-clipboard.desktop");
    if !enabled {
        if path.exists() {
            fs::remove_file(&path).map_err(|error| error.to_string())?;
        }
        return Ok(());
    }
    let exe = std::env::current_exe().map_err(|error| error.to_string())?;
    let body = format!(
        "[Desktop Entry]\nType=Application\nName=Active Clipboard\nComment=Clipboard history from Skeptacular Apps\nExec={}\nTerminal=false\nCategories=Utility;\nX-GNOME-Autostart-enabled=true\n",
        exe.display()
    );
    fs::write(path, body).map_err(|error| error.to_string())
}

#[cfg(windows)]
fn windows_run_key(enabled: bool) -> Result<(), String> {
    let exe = std::env::current_exe().map_err(|error| error.to_string())?;
    let key = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run";
    let status = if enabled {
        Command::new("reg")
            .args([
                "add",
                key,
                "/v",
                "ActiveClipboard",
                "/t",
                "REG_SZ",
                "/d",
                &exe.display().to_string(),
                "/f",
            ])
            .status()
    } else {
        Command::new("reg")
            .args(["delete", key, "/v", "ActiveClipboard", "/f"])
            .status()
    }
    .map_err(|error| error.to_string())?;
    if enabled && !status.success() {
        return Err("Could not write the Windows startup entry.".into());
    }
    Ok(())
}

fn home() -> PathBuf {
    std::env::var_os("HOME")
        .or_else(|| std::env::var_os("USERPROFILE"))
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("."))
}

pub fn file_uris(text: &str) -> Vec<String> {
    let lines: Vec<&str> = text
        .lines()
        .map(str::trim)
        .filter(|line| !line.is_empty())
        .collect();
    if lines.is_empty() || !lines.iter().all(|line| line.starts_with("file://")) {
        return Vec::new();
    }
    lines
        .iter()
        .filter_map(|line| file_uri_to_path(line))
        .collect()
}

fn file_uri_to_path(uri: &str) -> Option<String> {
    let rest = uri.strip_prefix("file://")?;
    let path = rest.split('?').next().unwrap_or(rest);
    let decoded = percent_decode(path);
    #[cfg(windows)]
    {
        let trimmed = decoded.trim_start_matches('/');
        if trimmed.len() >= 3 && trimmed.as_bytes()[1] == b':' {
            return Some(trimmed.replace('/', "\\"));
        }
    }
    if decoded.is_empty() {
        None
    } else {
        Some(decoded)
    }
}

fn percent_decode(text: &str) -> String {
    let bytes = text.as_bytes();
    let mut out = Vec::new();
    let mut index = 0;
    while index < bytes.len() {
        if bytes[index] == b'%' && index + 2 < bytes.len() {
            if let Ok(value) = u8::from_str_radix(
                std::str::from_utf8(&bytes[index + 1..index + 3]).unwrap_or(""),
                16,
            ) {
                out.push(value);
                index += 3;
                continue;
            }
        }
        out.push(bytes[index]);
        index += 1;
    }
    String::from_utf8_lossy(&out).to_string()
}

pub fn encode_png(width: u32, height: u32, rgba: &[u8]) -> Result<Vec<u8>, String> {
    let mut output = Vec::new();
    let mut encoder = png::Encoder::new(&mut output, width, height);
    encoder.set_color(png::ColorType::Rgba);
    encoder.set_depth(png::BitDepth::Eight);
    let mut writer = encoder.write_header().map_err(|error| error.to_string())?;
    writer
        .write_image_data(rgba)
        .map_err(|error| error.to_string())?;
    writer.finish().map_err(|error| error.to_string())?;
    Ok(output)
}
