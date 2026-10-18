use active_clipboard_core::{
    apply_transform, authorize, conflicts, filter_history, nudge_eligible, offered_transforms,
    promote, render_pack, render_snippet, AppSettings, AppStore, Authorization, Brand, Clip,
    ClipDraft, ClipKind, ContextPack, HandoffSection, IngestResult, PackBuilder, PackRenderOptions,
    PackTemplate, Snippet, SnippetContext, SnippetEngine, SnippetPromotion, TransformContext,
    TransformId,
};
use chrono::Utc;
use serde::{Deserialize, Serialize};
use tauri::{AppHandle, Emitter, Manager};
use uuid::Uuid;

use crate::hotkeys::{self, chord_label};
use crate::platform::{self, PlatformInfo};
use crate::AppState;

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct TransformChoice {
    id: String,
    title: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ClipView {
    id: String,
    preview: String,
    primary: String,
    primary_label: String,
    language: Option<String>,
    color_hex: Option<String>,
    sensitive: bool,
    pinned: bool,
    source: Option<String>,
    created_at: String,
    transforms: Vec<TransformChoice>,
    image_data_url: Option<String>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SnippetView {
    id: String,
    title: String,
    body: String,
    tags: Vec<String>,
    notes: String,
    variables: Vec<String>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PackView {
    id: String,
    title: String,
    template: String,
    template_title: String,
    updated_at: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SettingsView {
    hotkey: String,
    hotkey_warning: String,
    retention_count: i64,
    retention_days: i64,
    sensitive_ttl_seconds: f64,
    launch_at_login: bool,
    restore_clipboard_after_paste: bool,
    denied_app_names: Vec<String>,
    denied_bundle_ids: Vec<String>,
    ai_enabled: bool,
    ai_provider: String,
    ai_endpoint: String,
    ai_note: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Snapshot {
    clips: Vec<ClipView>,
    snippets: Vec<SnippetView>,
    packs: Vec<PackView>,
    settings: SettingsView,
    nudge: bool,
    nudge_message: String,
    nudge_buy: String,
    nudge_dismiss: String,
    coffee_title: String,
    also_title: String,
    platform: PlatformInfo,
    status: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PasteRequest {
    pub id: String,
    pub transform: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PinRequest {
    id: String,
    pinned: bool,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct IdRequest {
    id: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SnippetSave {
    id: Option<String>,
    title: String,
    body: String,
    tags: Vec<String>,
    notes: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SnippetPaste {
    id: String,
    values: Vec<(String, String)>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SectionAssignment {
    clip_id: String,
    section: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PackRequest {
    title: String,
    template: String,
    clip_ids: Vec<String>,
    sections: Vec<SectionAssignment>,
    notes: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SettingsPatch {
    retention_count: Option<i64>,
    retention_days: Option<i64>,
    sensitive_ttl_seconds: Option<f64>,
    launch_at_login: Option<bool>,
    restore_clipboard_after_paste: Option<bool>,
    denied_app_names: Option<Vec<String>>,
    denied_bundle_ids: Option<Vec<String>>,
    ai_enabled: Option<bool>,
    ai_provider: Option<String>,
    ai_endpoint: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct HotkeyRequest {
    code: String,
    modifiers: Vec<String>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct HotkeyResponse {
    hotkey: String,
    warning: String,
    registered: bool,
}

#[derive(Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SnapshotQuery {
    #[serde(default)]
    pub search: String,
    pub kind: Option<String>,
}

pub fn snapshot(state: &AppState, query: Option<SnapshotQuery>) -> Snapshot {
    let query = query.unwrap_or_default();
    let store = state.store.lock().expect("store");
    let now = Utc::now();
    let settings = store.load_settings();
    let kind = query.kind.as_deref().and_then(parse_kind);
    let clips = filter_history(&store.load_clips(now), &query.search, kind)
        .into_iter()
        .map(|clip| clip_view(&store, clip))
        .collect();
    let snippets = store
        .load_snippets(now)
        .snippets
        .into_iter()
        .map(snippet_view)
        .collect();
    let packs = store.load_packs().into_iter().map(pack_view).collect();
    let nudge = nudge_eligible(
        settings.successful_paste_count,
        settings.first_launch_at,
        now,
        settings.coffee_nudge_dismissed_forever,
    );
    let status = state.status.lock().expect("status").clone();
    Snapshot {
        clips,
        snippets,
        packs,
        settings: settings_view(&settings),
        nudge,
        nudge_message: Brand::NUDGE_MESSAGE.into(),
        nudge_buy: Brand::NUDGE_BUY.into(),
        nudge_dismiss: Brand::NUDGE_DISMISS.into(),
        coffee_title: Brand::BUY_ME_A_COFFEE_MENU_TITLE.into(),
        also_title: Brand::ALSO_FROM_MENU_TITLE.into(),
        platform: platform::info(),
        status,
    }
}

fn clip_view(store: &AppStore, clip: Clip) -> ClipView {
    let text = clip.plain_text.clone().unwrap_or_default();
    let transforms = if clip.classification.is_sensitive || text.trim().is_empty() {
        Vec::new()
    } else {
        offered_transforms(&clip.classification, &text)
            .into_iter()
            .map(|id| TransformChoice {
                id: id.as_str().into(),
                title: id.title().into(),
            })
            .collect()
    };
    let image_data_url = clip.image_relative_path.as_deref().and_then(|relative| {
        let bytes = store.load_image(relative)?;
        if bytes.len() > 200_000 {
            return None;
        }
        Some(format!("data:image/png;base64,{}", base64_encode(&bytes)))
    });
    ClipView {
        id: clip.id.to_string(),
        preview: clip.masked_preview(240),
        primary: clip.classification.primary.as_str().into(),
        primary_label: clip.classification.primary.label().into(),
        language: clip.classification.language.clone(),
        color_hex: clip.classification.color_hex.clone(),
        sensitive: clip.classification.is_sensitive,
        pinned: clip.pinned,
        source: clip.source_app_name.clone(),
        created_at: clip
            .created_at
            .to_rfc3339_opts(chrono::SecondsFormat::Secs, true),
        transforms,
        image_data_url,
    }
}

fn snippet_view(snippet: Snippet) -> SnippetView {
    SnippetView {
        id: snippet.id.to_string(),
        title: snippet.title.clone(),
        body: snippet.body.clone(),
        tags: snippet.tags.clone(),
        notes: snippet.notes.clone(),
        variables: SnippetEngine::user_variables(&snippet.body)
            .into_iter()
            .map(|item| item.name)
            .collect(),
    }
}

fn pack_view(pack: ContextPack) -> PackView {
    PackView {
        id: pack.id.to_string(),
        title: pack.title,
        template: match pack.template {
            PackTemplate::PlainBundle => "plainBundle",
            PackTemplate::HandoffTaskRecord => "handoffTaskRecord",
        }
        .into(),
        template_title: pack.template.title().into(),
        updated_at: pack
            .updated_at
            .to_rfc3339_opts(chrono::SecondsFormat::Secs, true),
    }
}

fn settings_view(settings: &AppSettings) -> SettingsView {
    let mut warnings: Vec<String> = conflicts(&settings.hotkey)
        .into_iter()
        .map(|item| format!("{}: {}.", item.system_shortcut, item.reason))
        .collect();
    if let Some(extra) = hotkeys::extra_warning(&settings.hotkey) {
        warnings.push(extra);
    }
    let ai_note = match authorize(settings, false) {
        Authorization::Allowed { .. } => "AI is marked on and an endpoint is saved. This build still does not send clipboard text anywhere.".into(),
        Authorization::Denied(message) => message,
    };
    SettingsView {
        hotkey: chord_label(&settings.hotkey),
        hotkey_warning: warnings.join(" "),
        retention_count: settings.retention_count,
        retention_days: settings.retention_days,
        sensitive_ttl_seconds: settings.privacy.sensitive_ttl,
        launch_at_login: settings.launch_at_login,
        restore_clipboard_after_paste: settings.restore_clipboard_after_paste,
        denied_app_names: settings.privacy.denied_app_names.clone(),
        denied_bundle_ids: settings.privacy.denied_bundle_ids.clone(),
        ai_enabled: settings.ai.enabled,
        ai_provider: match settings.ai.provider {
            active_clipboard_core::AiProvider::Off => "off",
            active_clipboard_core::AiProvider::Ollama => "ollama",
            active_clipboard_core::AiProvider::OpenAiCompatible => "openAICompatible",
        }
        .into(),
        ai_endpoint: settings.ai.endpoint.clone(),
        ai_note,
    }
}

pub fn paste_clip(
    app: &AppHandle,
    state: &AppState,
    request: PasteRequest,
) -> Result<String, String> {
    let id = parse_id(&request.id)?;
    let store = state.store.lock().map_err(|error| error.to_string())?;
    let clip = store
        .load_clips(Utc::now())
        .into_iter()
        .find(|clip| clip.id == id)
        .ok_or("That clip is no longer in history.")?;
    if request.transform.is_none() {
        let text_empty = clip
            .plain_text
            .as_deref()
            .map(str::trim)
            .unwrap_or("")
            .is_empty()
            && clip.url_string.as_deref().unwrap_or("").is_empty()
            && clip.file_paths.is_empty();
        if text_empty {
            if let Some(relative) = clip.image_relative_path.clone() {
                let bytes = store
                    .load_image(&relative)
                    .ok_or("The image file for that clip is missing.")?;
                let settings = store.load_settings();
                drop(store);
                return finish_image_paste(app, state, &settings, &bytes);
            }
        }
    }
    let text = paste_payload(&clip, request.transform.as_deref())?;
    let settings = store.load_settings();
    drop(store);
    finish_paste(app, state, &settings, &text)
}

fn paste_payload(clip: &Clip, transform: Option<&str>) -> Result<String, String> {
    if let Some(name) = transform {
        let id = TransformId::parse(name).ok_or("Unknown transform.")?;
        let plain = clip.plain_text.clone().unwrap_or_default();
        if clip.classification.is_sensitive {
            return Err("Transforms are not offered for a detected secret.".into());
        }
        return Ok(apply_transform(
            id,
            TransformContext {
                plain_text: &plain,
                html: clip.html.as_deref(),
                language: clip.classification.language.as_deref(),
            },
        ));
    }
    if let Some(text) = clip
        .plain_text
        .clone()
        .filter(|text| !text.trim().is_empty())
    {
        return Ok(text);
    }
    if let Some(url) = clip.url_string.clone().filter(|url| !url.is_empty()) {
        return Ok(url);
    }
    if !clip.file_paths.is_empty() {
        return Ok(clip.file_paths.join("\n"));
    }
    if clip.image_relative_path.is_some() {
        return Err("That image clip could not be loaded.".into());
    }
    Err("That clip has nothing to paste.".into())
}

pub fn pin_clip(state: &AppState, request: PinRequest) -> Result<(), String> {
    let id = parse_id(&request.id)?;
    let store = state.store.lock().map_err(|error| error.to_string())?;
    store
        .set_pinned(id, request.pinned, Utc::now())
        .map(|_| ())
        .map_err(|error| error.to_string())
}

pub fn delete_clip(state: &AppState, request: IdRequest) -> Result<(), String> {
    let id = parse_id(&request.id)?;
    let store = state.store.lock().map_err(|error| error.to_string())?;
    store
        .delete_clip(id, Utc::now())
        .map_err(|error| error.to_string())
}

pub fn promote_clip(state: &AppState, request: IdRequest) -> Result<(), String> {
    let id = parse_id(&request.id)?;
    let store = state.store.lock().map_err(|error| error.to_string())?;
    let clip = store
        .load_clips(Utc::now())
        .into_iter()
        .find(|clip| clip.id == id)
        .ok_or("That clip is gone.")?;
    match promote(&clip, Utc::now(), Uuid::new_v4()) {
        SnippetPromotion::RefusedSensitive => {
            Err("Detected secrets cannot be saved as snippets.".into())
        }
        SnippetPromotion::Snippet(snippet) => store
            .save_snippet(&snippet)
            .map_err(|error| error.to_string()),
    }
}

pub fn save_snippet(state: &AppState, request: SnippetSave) -> Result<(), String> {
    let now = Utc::now();
    let store = state.store.lock().map_err(|error| error.to_string())?;
    let existing = request
        .id
        .as_deref()
        .and_then(|id| Uuid::parse_str(id).ok())
        .and_then(|id| {
            store
                .load_snippets(now)
                .snippets
                .into_iter()
                .find(|snippet| snippet.id == id)
        });
    let id = existing
        .as_ref()
        .map(|snippet| snippet.id)
        .unwrap_or_else(Uuid::new_v4);
    let filename = existing
        .as_ref()
        .map(|snippet| snippet.filename.clone())
        .unwrap_or_else(|| active_clipboard_core::SnippetFilenames::make(&request.title, id));
    let snippet = Snippet {
        id,
        title: request.title.trim().to_string(),
        body: request.body,
        tags: request
            .tags
            .into_iter()
            .map(|tag| tag.trim().to_string())
            .filter(|tag| !tag.is_empty())
            .collect(),
        notes: request.notes,
        created_at: existing
            .as_ref()
            .map(|snippet| snippet.created_at)
            .unwrap_or(now),
        updated_at: now,
        filename,
    };
    if snippet.title.is_empty() {
        return Err("A snippet needs a title.".into());
    }
    store
        .save_snippet(&snippet)
        .map_err(|error| error.to_string())
}

pub fn delete_snippet(state: &AppState, request: IdRequest) -> Result<(), String> {
    let id = parse_id(&request.id)?;
    let store = state.store.lock().map_err(|error| error.to_string())?;
    store.delete_snippet(id).map_err(|error| error.to_string())
}

pub fn paste_snippet(
    app: &AppHandle,
    state: &AppState,
    request: SnippetPaste,
) -> Result<String, String> {
    let id = parse_id(&request.id)?;
    let store = state.store.lock().map_err(|error| error.to_string())?;
    let snippet = store
        .load_snippets(Utc::now())
        .snippets
        .into_iter()
        .find(|snippet| snippet.id == id)
        .ok_or("That snippet is gone.")?;
    let clipboard = newest_safe_text(&store);
    let settings = store.load_settings();
    drop(store);
    let offset = local_offset();
    let text = render_snippet(
        &snippet.body,
        &SnippetContext {
            clipboard,
            selection: String::new(),
            date: Utc::now(),
            time_zone_offset_seconds: offset,
            values: request.values,
        },
    );
    finish_paste(app, state, &settings, &text)
}

pub fn preview_pack(state: &AppState, request: PackRequest) -> Result<String, String> {
    let store = state.store.lock().map_err(|error| error.to_string())?;
    let pack = build_pack(&store, &request)?;
    Ok(render_pack(
        &pack,
        PackRenderOptions {
            time_zone_offset_seconds: local_offset(),
            include_empty_sections: true,
        },
    ))
}

pub fn save_pack(state: &AppState, request: PackRequest) -> Result<(), String> {
    let store = state.store.lock().map_err(|error| error.to_string())?;
    let pack = build_pack(&store, &request)?;
    store.save_pack(&pack).map_err(|error| error.to_string())
}

pub fn delete_pack(state: &AppState, request: IdRequest) -> Result<(), String> {
    let id = parse_id(&request.id)?;
    let store = state.store.lock().map_err(|error| error.to_string())?;
    store.delete_pack(id).map_err(|error| error.to_string())
}

pub fn paste_pack(app: &AppHandle, state: &AppState, request: IdRequest) -> Result<String, String> {
    let id = parse_id(&request.id)?;
    let store = state.store.lock().map_err(|error| error.to_string())?;
    let pack = store
        .load_packs()
        .into_iter()
        .find(|pack| pack.id == id)
        .ok_or("That pack is gone.")?;
    let settings = store.load_settings();
    let text = render_pack(
        &pack,
        PackRenderOptions {
            time_zone_offset_seconds: local_offset(),
            include_empty_sections: true,
        },
    );
    drop(store);
    finish_paste(app, state, &settings, &text)
}

fn build_pack(store: &AppStore, request: &PackRequest) -> Result<ContextPack, String> {
    if request.clip_ids.len() < 2 {
        return Err("A context pack needs at least two clips.".into());
    }
    let template = match request.template.as_str() {
        "plainBundle" => PackTemplate::PlainBundle,
        "handoffTaskRecord" => PackTemplate::HandoffTaskRecord,
        _ => return Err("Unknown pack template.".into()),
    };
    let clips_now = store.load_clips(Utc::now());
    let mut clips = Vec::new();
    for id in &request.clip_ids {
        let id = parse_id(id)?;
        let clip = clips_now
            .iter()
            .find(|clip| clip.id == id)
            .ok_or("One of the selected clips is gone.")?;
        clips.push(clip.clone());
    }
    let mut sections = Vec::new();
    for assignment in &request.sections {
        let id = parse_id(&assignment.clip_id)?;
        let section = match assignment.section.as_str() {
            "requester" => HandoffSection::Requester,
            "outcome" => HandoffSection::Outcome,
            "sources" => HandoffSection::Sources,
            "acceptanceCriteria" => HandoffSection::AcceptanceCriteria,
            "boundaries" => HandoffSection::Boundaries,
            "blockerRule" => HandoffSection::BlockerRule,
            "receipts" => HandoffSection::Receipts,
            _ => return Err("Unknown handoff section.".into()),
        };
        sections.push((id, section));
    }
    let title = if request.title.trim().is_empty() {
        "Context pack".to_string()
    } else {
        request.title.trim().to_string()
    };
    Ok(PackBuilder::make(
        &title,
        template,
        &clips,
        &sections,
        &request.notes,
        Utc::now(),
        Uuid::new_v4(),
    ))
}

pub fn update_settings(state: &AppState, patch: SettingsPatch) -> Result<(), String> {
    let store = state.store.lock().map_err(|error| error.to_string())?;
    let mut settings = store.load_settings();
    if let Some(count) = patch.retention_count {
        settings.retention_count = count.clamp(1, 5000);
    }
    if let Some(days) = patch.retention_days {
        settings.retention_days = days.clamp(0, 3650);
    }
    if let Some(ttl) = patch.sensitive_ttl_seconds {
        settings.privacy.sensitive_ttl = ttl.clamp(10.0, 86_400.0);
    }
    if let Some(enabled) = patch.launch_at_login {
        settings.launch_at_login = enabled;
        platform::apply_launch_at_login(enabled)?;
    }
    if let Some(restore) = patch.restore_clipboard_after_paste {
        settings.restore_clipboard_after_paste = restore;
    }
    if let Some(names) = patch.denied_app_names {
        settings.privacy.denied_app_names = clean_lines(names);
    }
    if let Some(ids) = patch.denied_bundle_ids {
        settings.privacy.denied_bundle_ids = clean_lines(ids);
    }
    if let Some(enabled) = patch.ai_enabled {
        settings.ai.enabled = enabled;
    }
    if let Some(provider) = patch.ai_provider {
        settings.ai.provider = match provider.as_str() {
            "ollama" => active_clipboard_core::AiProvider::Ollama,
            "openAICompatible" => active_clipboard_core::AiProvider::OpenAiCompatible,
            _ => active_clipboard_core::AiProvider::Off,
        };
        if settings.ai.provider == active_clipboard_core::AiProvider::Off {
            settings.ai.enabled = false;
        }
    }
    if let Some(endpoint) = patch.ai_endpoint {
        settings.ai.endpoint = endpoint.trim().to_string();
    }
    store
        .save_settings(&settings)
        .map_err(|error| error.to_string())?;
    store
        .apply_retention(&settings, Utc::now())
        .map_err(|error| error.to_string())?;
    Ok(())
}

pub fn set_hotkey(
    app: &AppHandle,
    state: &AppState,
    request: HotkeyRequest,
) -> Result<HotkeyResponse, String> {
    let mut config = hotkeys::config_from_dom(&request.code, &request.modifiers)?;
    config.display = chord_label(&config);
    let shortcut = hotkeys::shortcut_from_hotkey(&config)?;
    let registered = register_shortcut(app, shortcut);
    let store = state.store.lock().map_err(|error| error.to_string())?;
    let mut settings = store.load_settings();
    settings.hotkey = config;
    store
        .save_settings(&settings)
        .map_err(|error| error.to_string())?;
    drop(store);
    let warning = settings_view(&settings).hotkey_warning;
    if !registered {
        *state.status.lock().map_err(|error| error.to_string())? =
            "The global hotkey could not be registered.".into();
    } else {
        *state.status.lock().map_err(|error| error.to_string())? = String::new();
    }
    Ok(HotkeyResponse {
        hotkey: settings.hotkey.display.clone(),
        warning,
        registered,
    })
}

pub fn dismiss_nudge(state: &AppState) -> Result<(), String> {
    let store = state.store.lock().map_err(|error| error.to_string())?;
    let mut settings = store.load_settings();
    settings.coffee_nudge_dismissed_forever = true;
    store
        .save_settings(&settings)
        .map_err(|error| error.to_string())
}

pub fn open_coffee(state: &AppState) -> Result<(), String> {
    platform::open_url(Brand::BUY_ME_A_COFFEE_URL)?;
    dismiss_nudge(state)
}

pub fn open_also() -> Result<(), String> {
    platform::open_url(Brand::ALSO_FROM_URL)
}

pub fn ingest_draft(state: &AppState, draft: ClipDraft) -> Result<bool, String> {
    let store = state.store.lock().map_err(|error| error.to_string())?;
    let settings = store.load_settings();
    match store.ingest(&draft, &settings, Utc::now()) {
        Ok(IngestResult::Stored(_) | IngestResult::Refreshed(_)) => Ok(true),
        Ok(IngestResult::Rejected(_) | IngestResult::IgnoredEmpty) => Ok(false),
        Err(error) => Err(error),
    }
}

pub fn recent_menu_clips(state: &AppState) -> Vec<(String, String)> {
    let store = state.store.lock().expect("store");
    store
        .load_clips(Utc::now())
        .into_iter()
        .take(8)
        .map(|clip| (clip.id.to_string(), clip.menu_title()))
        .collect()
}

fn finish_paste(
    app: &AppHandle,
    state: &AppState,
    settings: &AppSettings,
    text: &str,
) -> Result<String, String> {
    let restore = note_successful_paste(state, settings)?;
    hide_panel(app);
    let message = platform::deliver(text, restore, &state.suppress);
    publish_status(app, state, &message);
    Ok(message)
}

fn finish_image_paste(
    app: &AppHandle,
    state: &AppState,
    settings: &AppSettings,
    png: &[u8],
) -> Result<String, String> {
    let restore = note_successful_paste(state, settings)?;
    hide_panel(app);
    let message = platform::deliver_image(png, restore, &state.suppress);
    publish_status(app, state, &message);
    Ok(message)
}

fn note_successful_paste(state: &AppState, settings: &AppSettings) -> Result<bool, String> {
    let store = state.store.lock().map_err(|error| error.to_string())?;
    let mut settings = settings.clone();
    settings.successful_paste_count = settings.successful_paste_count.saturating_add(1);
    store
        .save_settings(&settings)
        .map_err(|error| error.to_string())?;
    Ok(settings.restore_clipboard_after_paste)
}

fn hide_panel(app: &AppHandle) {
    if let Some(window) = app.get_webview_window("main") {
        let _ = window.hide();
    }
}

fn publish_status(app: &AppHandle, state: &AppState, message: &str) {
    if let Ok(mut status) = state.status.lock() {
        *status = message.to_string();
    }
    let _ = app.emit("status", message);
}

fn newest_safe_text(store: &AppStore) -> String {
    store
        .load_clips(Utc::now())
        .into_iter()
        .find(|clip| !clip.classification.is_sensitive)
        .and_then(|clip| clip.plain_text.or(clip.url_string))
        .unwrap_or_default()
}

fn local_offset() -> i32 {
    chrono::Local::now().offset().local_minus_utc()
}

fn clean_lines(lines: Vec<String>) -> Vec<String> {
    lines
        .into_iter()
        .map(|line| line.trim().to_string())
        .filter(|line| !line.is_empty())
        .collect()
}

fn parse_id(value: &str) -> Result<Uuid, String> {
    Uuid::parse_str(value).map_err(|_| "Bad id.".into())
}

pub(crate) fn register_shortcut(
    app: &AppHandle,
    shortcut: tauri_plugin_global_shortcut::Shortcut,
) -> bool {
    use tauri_plugin_global_shortcut::GlobalShortcutExt;
    let shortcut_api = app.global_shortcut();
    let _ = shortcut_api.unregister_all();
    shortcut_api.register(shortcut).is_ok()
}

fn base64_encode(bytes: &[u8]) -> String {
    const TABLE: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::new();
    let mut index = 0;
    while index + 3 <= bytes.len() {
        let chunk = ((bytes[index] as u32) << 16)
            | ((bytes[index + 1] as u32) << 8)
            | bytes[index + 2] as u32;
        out.push(TABLE[((chunk >> 18) & 63) as usize] as char);
        out.push(TABLE[((chunk >> 12) & 63) as usize] as char);
        out.push(TABLE[((chunk >> 6) & 63) as usize] as char);
        out.push(TABLE[(chunk & 63) as usize] as char);
        index += 3;
    }
    if index < bytes.len() {
        let mut chunk = (bytes[index] as u32) << 16;
        if index + 1 < bytes.len() {
            chunk |= (bytes[index + 1] as u32) << 8;
        }
        out.push(TABLE[((chunk >> 18) & 63) as usize] as char);
        out.push(TABLE[((chunk >> 12) & 63) as usize] as char);
        if index + 1 < bytes.len() {
            out.push(TABLE[((chunk >> 6) & 63) as usize] as char);
            out.push('=');
        } else {
            out.push('=');
            out.push('=');
        }
    }
    out
}

fn parse_kind(raw: &str) -> Option<ClipKind> {
    ClipKind::ALL.into_iter().find(|kind| kind.as_str() == raw)
}

pub mod api {
    use super::*;
    use tauri::{AppHandle, Emitter, State};

    fn changed(app: &AppHandle) {
        crate::rebuild_tray(app);
        let _ = app.emit("history-changed", ());
    }

    #[tauri::command]
    pub fn snapshot(state: State<AppState>, query: Option<SnapshotQuery>) -> Snapshot {
        super::snapshot(&state, query)
    }

    #[tauri::command]
    pub fn paste_clip(
        app: AppHandle,
        state: State<AppState>,
        request: PasteRequest,
    ) -> Result<String, String> {
        let message = super::paste_clip(&app, &state, request)?;
        changed(&app);
        Ok(message)
    }

    #[tauri::command]
    pub fn pin_clip(
        app: AppHandle,
        state: State<AppState>,
        request: PinRequest,
    ) -> Result<(), String> {
        super::pin_clip(&state, request)?;
        changed(&app);
        Ok(())
    }

    #[tauri::command]
    pub fn delete_clip(
        app: AppHandle,
        state: State<AppState>,
        request: IdRequest,
    ) -> Result<(), String> {
        super::delete_clip(&state, request)?;
        changed(&app);
        Ok(())
    }

    #[tauri::command]
    pub fn promote_clip(
        app: AppHandle,
        state: State<AppState>,
        request: IdRequest,
    ) -> Result<(), String> {
        super::promote_clip(&state, request)?;
        changed(&app);
        Ok(())
    }

    #[tauri::command]
    pub fn save_snippet(
        app: AppHandle,
        state: State<AppState>,
        request: SnippetSave,
    ) -> Result<(), String> {
        super::save_snippet(&state, request)?;
        changed(&app);
        Ok(())
    }

    #[tauri::command]
    pub fn delete_snippet(
        app: AppHandle,
        state: State<AppState>,
        request: IdRequest,
    ) -> Result<(), String> {
        super::delete_snippet(&state, request)?;
        changed(&app);
        Ok(())
    }

    #[tauri::command]
    pub fn paste_snippet(
        app: AppHandle,
        state: State<AppState>,
        request: SnippetPaste,
    ) -> Result<String, String> {
        let message = super::paste_snippet(&app, &state, request)?;
        changed(&app);
        Ok(message)
    }

    #[tauri::command]
    pub fn preview_pack(state: State<AppState>, request: PackRequest) -> Result<String, String> {
        super::preview_pack(&state, request)
    }

    #[tauri::command]
    pub fn save_pack(
        app: AppHandle,
        state: State<AppState>,
        request: PackRequest,
    ) -> Result<(), String> {
        super::save_pack(&state, request)?;
        changed(&app);
        Ok(())
    }

    #[tauri::command]
    pub fn delete_pack(
        app: AppHandle,
        state: State<AppState>,
        request: IdRequest,
    ) -> Result<(), String> {
        super::delete_pack(&state, request)?;
        changed(&app);
        Ok(())
    }

    #[tauri::command]
    pub fn paste_pack(
        app: AppHandle,
        state: State<AppState>,
        request: IdRequest,
    ) -> Result<String, String> {
        let message = super::paste_pack(&app, &state, request)?;
        changed(&app);
        Ok(message)
    }

    #[tauri::command]
    pub fn update_settings(
        app: AppHandle,
        state: State<AppState>,
        patch: SettingsPatch,
    ) -> Result<(), String> {
        super::update_settings(&state, patch)?;
        changed(&app);
        Ok(())
    }

    #[tauri::command]
    pub fn set_hotkey(
        app: AppHandle,
        state: State<AppState>,
        request: HotkeyRequest,
    ) -> Result<HotkeyResponse, String> {
        let response = super::set_hotkey(&app, &state, request)?;
        changed(&app);
        Ok(response)
    }

    #[tauri::command]
    pub fn dismiss_nudge(app: AppHandle, state: State<AppState>) -> Result<(), String> {
        super::dismiss_nudge(&state)?;
        changed(&app);
        Ok(())
    }

    #[tauri::command]
    pub fn open_coffee(app: AppHandle, state: State<AppState>) -> Result<(), String> {
        super::open_coffee(&state)?;
        changed(&app);
        Ok(())
    }

    #[tauri::command]
    pub fn open_also() -> Result<(), String> {
        super::open_also()
    }
}
