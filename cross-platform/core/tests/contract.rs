use std::fs;
use std::path::PathBuf;

use active_clipboard_core::pack::PackRenderOptions;
use active_clipboard_core::snippet::{SnippetContext, SnippetPromotion};
use active_clipboard_core::transform::TransformContext;
use active_clipboard_core::*;
use chrono::Utc;
use serde_json::{json, Value};
use uuid::Uuid;

fn contract() -> Value {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../fixtures/contract.json");
    let text = fs::read_to_string(&path)
        .unwrap_or_else(|error| panic!("read {}: {error}", path.display()));
    serde_json::from_str(&text).expect("fixtures/contract.json")
}

fn kind(name: &str) -> ClipKind {
    match name {
        "sensitive" => ClipKind::Sensitive,
        "url" => ClipKind::Url,
        "email" => ClipKind::Email,
        "phone" => ClipKind::Phone,
        "color" => ClipKind::Color,
        "json" => ClipKind::Json,
        "code" => ClipKind::Code,
        "markdown" => ClipKind::Markdown,
        "filePath" => ClipKind::FilePath,
        "file" => ClipKind::File,
        "image" => ClipKind::Image,
        "date" => ClipKind::Date,
        "number" => ClipKind::Number,
        "plainText" => ClipKind::PlainText,
        other => panic!("unknown kind {other}"),
    }
}

fn section(name: &str) -> HandoffSection {
    match name {
        "requester" => HandoffSection::Requester,
        "outcome" => HandoffSection::Outcome,
        "sources" => HandoffSection::Sources,
        "acceptanceCriteria" => HandoffSection::AcceptanceCriteria,
        "boundaries" => HandoffSection::Boundaries,
        "blockerRule" => HandoffSection::BlockerRule,
        "receipts" => HandoffSection::Receipts,
        other => panic!("unknown section {other}"),
    }
}

fn template(name: &str) -> PackTemplate {
    match name {
        "plainBundle" => PackTemplate::PlainBundle,
        "handoffTaskRecord" => PackTemplate::HandoffTaskRecord,
        other => panic!("unknown template {other}"),
    }
}

fn provider(name: &str) -> AiProvider {
    match name {
        "off" => AiProvider::Off,
        "ollama" => AiProvider::Ollama,
        "openAICompatible" => AiProvider::OpenAiCompatible,
        other => panic!("unknown provider {other}"),
    }
}

fn opt_str(value: &Value, key: &str) -> Option<String> {
    value
        .get(key)
        .and_then(|item| item.as_str())
        .map(|item| item.to_string())
}

fn stamp(value: &str) -> chrono::DateTime<Utc> {
    parse_stamp(value).unwrap_or_else(|error| panic!("{error}"))
}

#[test]
fn shared_contract() {
    let doc = contract();
    brand(&doc["brand"]);
    classify_cases(&doc["classify"]);
    privacy_cases(&doc["privacy"]);
    verdict_cases(&doc["verdicts"]);
    transform_cases(&doc["transforms"]);
    offered_cases(&doc["offered"]);
    snippet_cases(&doc);
    pack_cases(&doc["packs"], &doc["templateTitles"]);
    nudge_cases(&doc["nudge"]);
    hotkey_cases(&doc["hotkeys"]);
    ai_cases(&doc["ai"]);
    hash_cases(&doc["hash"]);
    history_cases(&doc["history"]);
    retention_cases(&doc["retention"]);
    store_cases(&doc["store"]);
}

fn brand(value: &Value) {
    assert_eq!(Brand::DISPLAY_NAME, value["displayName"].as_str().unwrap());
    assert_eq!(Brand::TIP_URL, value["tipURL"].as_str().unwrap());
    assert_eq!(Brand::ALSO_FROM_URL, value["alsoFromURL"].as_str().unwrap());
    assert_eq!(
        Brand::TIP_MENU_TITLE,
        value["tipMenuTitle"].as_str().unwrap()
    );
    assert_eq!(
        Brand::ALSO_FROM_MENU_TITLE,
        value["alsoFromMenuTitle"].as_str().unwrap()
    );
    assert_eq!(
        Brand::BUNDLE_IDENTIFIER,
        value["bundleIdentifier"].as_str().unwrap()
    );
    assert_eq!(Brand::HOMEBREW_TAP, value["homebrewTap"].as_str().unwrap());
    assert_eq!(
        Brand::NUDGE_MESSAGE,
        value["nudgeMessage"].as_str().unwrap()
    );
    assert_eq!(Brand::NUDGE_BUY, value["nudgeBuy"].as_str().unwrap());
    assert_eq!(
        Brand::NUDGE_DISMISS,
        value["nudgeDismiss"].as_str().unwrap()
    );
    assert_eq!(
        Brand::PASTE_THRESHOLD,
        value["pasteThreshold"].as_i64().unwrap()
    );
    assert_eq!(
        Brand::DAY_THRESHOLD,
        value["dayThreshold"].as_i64().unwrap()
    );
}

fn classify_cases(value: &Value) {
    for case in value.as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let input = ClipInput {
            plain_text: opt_str(case, "plainText"),
            html: None,
            url_string: None,
            has_image: case
                .get("hasImage")
                .and_then(|item| item.as_bool())
                .unwrap_or(false),
            file_paths: case
                .get("filePaths")
                .and_then(|item| item.as_array())
                .map(|items| {
                    items
                        .iter()
                        .map(|item| item.as_str().unwrap().to_string())
                        .collect()
                })
                .unwrap_or_default(),
        };
        let result = classify(&input);
        assert_eq!(
            result.primary.as_str(),
            case["primary"].as_str().unwrap(),
            "{name} primary"
        );
        let tags: Vec<&str> = result.tags.iter().map(|tag| tag.as_str()).collect();
        let expected: Vec<&str> = case["tags"]
            .as_array()
            .unwrap()
            .iter()
            .map(|item| item.as_str().unwrap())
            .collect();
        assert_eq!(tags, expected, "{name} tags");
        assert_eq!(
            result.language.as_deref(),
            case.get("language").and_then(|item| item.as_str()),
            "{name} language"
        );
        assert_eq!(
            result.color_hex.as_deref(),
            case.get("colorHex").and_then(|item| item.as_str()),
            "{name} color"
        );
        assert_eq!(
            result.is_sensitive,
            case["isSensitive"].as_bool().unwrap(),
            "{name} sensitive"
        );
        assert_eq!(
            result.secret_kind.as_deref(),
            case.get("secretKind").and_then(|item| item.as_str()),
            "{name} secret"
        );
    }
}

fn privacy_cases(value: &Value) {
    for case in value.as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let text = case["text"].as_str().unwrap();
        let kinds: Vec<String> = detect_secrets(text)
            .into_iter()
            .map(|finding| finding.kind)
            .collect();
        let expected: Vec<String> = case["kinds"]
            .as_array()
            .unwrap()
            .iter()
            .map(|item| item.as_str().unwrap().to_string())
            .collect();
        assert_eq!(kinds, expected, "{name}");
        if let Some(masked) = case.get("masked").and_then(|item| item.as_str()) {
            assert_eq!(mask(text), masked, "{name} mask");
        }
    }
}

fn verdict_cases(value: &Value) {
    let policy = PrivacyPolicy::default_policy();
    for case in value.as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let draft = ClipDraft {
            plain_text: opt_str(case, "plainText"),
            source_app_name: opt_str(case, "sourceAppName"),
            source_bundle_id: opt_str(case, "sourceBundleID"),
            pasteboard_types: case
                .get("pasteboardTypes")
                .and_then(|item| item.as_array())
                .map(|items| {
                    items
                        .iter()
                        .map(|item| item.as_str().unwrap().to_string())
                        .collect()
                })
                .unwrap_or_default(),
            ..ClipDraft::default()
        };
        match verdict(&draft, &policy) {
            PrivacyVerdict::Reject(reason) => {
                assert_eq!(case["result"].as_str().unwrap(), "rejected", "{name}");
                assert_eq!(reason.as_str(), case["reason"].as_str().unwrap(), "{name}");
            }
            PrivacyVerdict::Allow { sensitive, .. } => {
                assert_eq!(case["result"].as_str().unwrap(), "allowed", "{name}");
                assert_eq!(sensitive, case["sensitive"].as_bool().unwrap(), "{name}");
            }
        }
    }
}

fn transform_cases(value: &Value) {
    for case in value.as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let id = TransformId::parse(case["id"].as_str().unwrap()).unwrap();
        let plain = case["plainText"].as_str().unwrap();
        let html = case.get("html").and_then(|item| item.as_str());
        let language = case.get("language").and_then(|item| item.as_str());
        let output = apply_transform(
            id,
            TransformContext {
                plain_text: plain,
                html,
                language,
            },
        );
        assert_eq!(output, case["expected"].as_str().unwrap(), "{name}");
    }
}

fn offered_cases(value: &Value) {
    for case in value.as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let classification = Classification {
            primary: kind(case["primary"].as_str().unwrap()),
            tags: case["tags"]
                .as_array()
                .unwrap()
                .iter()
                .map(|item| kind(item.as_str().unwrap()))
                .collect(),
            language: None,
            color_hex: None,
            is_sensitive: false,
            secret_kind: None,
        };
        let ids: Vec<&str> = offered_transforms(&classification, case["text"].as_str().unwrap())
            .into_iter()
            .map(|id| id.as_str())
            .collect();
        let expected: Vec<&str> = case["ids"]
            .as_array()
            .unwrap()
            .iter()
            .map(|item| item.as_str().unwrap())
            .collect();
        assert_eq!(ids, expected, "{name}");
    }
}

fn snippet_cases(doc: &Value) {
    for case in doc["snippets"].as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let template = case["template"].as_str().unwrap();
        if let Some(names) = case.get("names") {
            let got: Vec<String> = SnippetEngine::variables(template)
                .into_iter()
                .map(|item| item.name)
                .collect();
            let expected: Vec<String> = names
                .as_array()
                .unwrap()
                .iter()
                .map(|item| item.as_str().unwrap().to_string())
                .collect();
            assert_eq!(got, expected, "{name}");
        }
        if let Some(names) = case.get("userNames") {
            let got: Vec<String> = SnippetEngine::user_variables(template)
                .into_iter()
                .map(|item| item.name)
                .collect();
            let expected: Vec<String> = names
                .as_array()
                .unwrap()
                .iter()
                .map(|item| item.as_str().unwrap().to_string())
                .collect();
            assert_eq!(got, expected, "{name} users");
        }
        if let Some(expected) = case.get("expected").and_then(|item| item.as_str()) {
            let values = case
                .get("values")
                .and_then(|item| item.as_object())
                .map(|map| {
                    map.iter()
                        .map(|(key, value)| (key.clone(), value.as_str().unwrap().to_string()))
                        .collect()
                })
                .unwrap_or_default();
            let context = SnippetContext {
                clipboard: case
                    .get("clipboard")
                    .and_then(|item| item.as_str())
                    .unwrap_or("")
                    .to_string(),
                selection: case
                    .get("selection")
                    .and_then(|item| item.as_str())
                    .unwrap_or("")
                    .to_string(),
                date: case
                    .get("date")
                    .and_then(|item| item.as_str())
                    .map(stamp)
                    .unwrap_or_else(Utc::now),
                time_zone_offset_seconds: case
                    .get("timeZoneOffsetSeconds")
                    .and_then(|item| item.as_i64())
                    .unwrap_or(0) as i32,
                values,
            };
            assert_eq!(render_snippet(template, &context), expected, "{name}");
        }
    }

    let file = &doc["snippetFile"];
    let snippet = Snippet {
        id: Uuid::parse_str(file["id"].as_str().unwrap()).unwrap(),
        title: file["title"].as_str().unwrap().to_string(),
        body: file["body"].as_str().unwrap().to_string(),
        tags: file["tags"]
            .as_array()
            .unwrap()
            .iter()
            .map(|item| item.as_str().unwrap().to_string())
            .collect(),
        notes: file["notes"].as_str().unwrap().to_string(),
        created_at: stamp(file["created"].as_str().unwrap()),
        updated_at: stamp(file["updated"].as_str().unwrap()),
        filename: file["filename"].as_str().unwrap().to_string(),
    };
    assert_eq!(
        SnippetMarkdown::serialize(&snippet),
        file["serialized"].as_str().unwrap()
    );
    let parsed = SnippetMarkdown::parse(
        file["serialized"].as_str().unwrap(),
        snippet.filename.as_str(),
        snippet.created_at,
    );
    assert_eq!(parsed.id, snippet.id);
    assert_eq!(parsed.title, snippet.title);
    assert_eq!(parsed.body, snippet.body);
    assert_eq!(parsed.tags, snippet.tags);
    assert_eq!(parsed.notes, snippet.notes);
    assert_eq!(parsed.created_at, snippet.created_at);
    assert_eq!(parsed.updated_at, snippet.updated_at);

    let loose = &doc["snippetLoose"];
    let parsed = SnippetMarkdown::parse(
        loose["text"].as_str().unwrap(),
        loose["filename"].as_str().unwrap(),
        stamp("2026-10-16T15:04:00Z"),
    );
    assert_eq!(parsed.title, loose["title"].as_str().unwrap());
    assert_eq!(parsed.body, loose["body"].as_str().unwrap());

    let filename = &doc["filename"];
    assert_eq!(
        SnippetFilenames::make(
            filename["title"].as_str().unwrap(),
            Uuid::parse_str(filename["id"].as_str().unwrap()).unwrap()
        ),
        filename["expected"].as_str().unwrap()
    );

    let promote_case = &doc["promote"];
    let now = stamp("2026-10-16T15:04:00Z");
    let clip = text_clip(
        "00000000-0000-0000-0000-0000000000d1",
        promote_case["text"].as_str().unwrap(),
        None,
        now,
        false,
    );
    match promote(
        &clip,
        now,
        Uuid::parse_str("11111111-1111-1111-1111-111111111111").unwrap(),
    ) {
        SnippetPromotion::Snippet(snippet) => {
            assert_eq!(snippet.title, promote_case["title"].as_str().unwrap());
            assert_eq!(snippet.body, promote_case["body"].as_str().unwrap());
            let tags: Vec<String> = promote_case["tags"]
                .as_array()
                .unwrap()
                .iter()
                .map(|item| item.as_str().unwrap().to_string())
                .collect();
            assert_eq!(snippet.tags, tags);
            assert_eq!(snippet.notes, promote_case["notes"].as_str().unwrap());
            assert!(snippet
                .filename
                .starts_with(promote_case["filenamePrefix"].as_str().unwrap()));
            assert!(snippet
                .filename
                .ends_with(promote_case["filenameSuffix"].as_str().unwrap()));
        }
        SnippetPromotion::RefusedSensitive => panic!("expected a snippet"),
    }
    let secret = text_clip(
        "00000000-0000-0000-0000-0000000000d2",
        doc["promoteSecret"]["text"].as_str().unwrap(),
        None,
        now,
        false,
    );
    assert!(matches!(
        promote(&secret, now, Uuid::new_v4()),
        SnippetPromotion::RefusedSensitive
    ));
}

fn pack_cases(value: &Value, titles: &Value) {
    assert_eq!(
        PackTemplate::PlainBundle.title(),
        titles["plainBundle"].as_str().unwrap()
    );
    assert_eq!(
        PackTemplate::HandoffTaskRecord.title(),
        titles["handoffTaskRecord"].as_str().unwrap()
    );
    for case in value.as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let mut clips = Vec::new();
        let mut sections = Vec::new();
        for clip_value in case["clips"].as_array().unwrap() {
            let at = stamp(clip_value["at"].as_str().unwrap());
            let clip = text_clip(
                clip_value["id"].as_str().unwrap(),
                clip_value["text"].as_str().unwrap(),
                Some(clip_value["source"].as_str().unwrap()),
                at,
                false,
            );
            if let Some(section_name) = clip_value.get("section").and_then(|item| item.as_str()) {
                sections.push((clip.id, section(section_name)));
            }
            clips.push(clip);
        }
        let pack = PackBuilder::make(
            case["title"].as_str().unwrap(),
            template(case["template"].as_str().unwrap()),
            &clips,
            &sections,
            "",
            stamp("2026-10-16T15:06:00Z"),
            Uuid::parse_str("00000000-0000-0000-0000-0000000000ee").unwrap(),
        );
        let rendered = render_pack(
            &pack,
            PackRenderOptions {
                time_zone_offset_seconds: case["timeZoneOffsetSeconds"].as_i64().unwrap() as i32,
                include_empty_sections: true,
            },
        );
        assert_eq!(
            rendered,
            case["expected"].as_str().unwrap(),
            "{name}\n{rendered}"
        );
        if let Some(absent) = case.get("absent").and_then(|item| item.as_array()) {
            for needle in absent {
                assert!(!rendered.contains(needle.as_str().unwrap()), "{name}");
            }
        }
    }
}

fn nudge_cases(value: &Value) {
    for case in value.as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let eligible = nudge_eligible(
            case["pastes"].as_i64().unwrap(),
            case.get("firstLaunchAt")
                .and_then(|item| item.as_str())
                .map(stamp),
            stamp(case["now"].as_str().unwrap()),
            case["dismissedForever"].as_bool().unwrap(),
        );
        assert_eq!(eligible, case["eligible"].as_bool().unwrap(), "{name}");
    }
}

fn hotkey_cases(value: &Value) {
    for case in value.as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let config = HotkeyConfig {
            key_code: case["keyCode"].as_u64().unwrap() as u32,
            carbon_modifiers: case["carbonModifiers"].as_u64().unwrap() as u32,
            display: String::new(),
        };
        let reasons: Vec<String> = conflicts(&config)
            .into_iter()
            .map(|item| item.reason)
            .collect();
        let expected: Vec<String> = case["reasons"]
            .as_array()
            .unwrap()
            .iter()
            .map(|item| item.as_str().unwrap().to_string())
            .collect();
        assert_eq!(reasons, expected, "{name}");
    }
}

fn ai_cases(value: &Value) {
    for case in value.as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let mut settings = AppSettings::default();
        settings.ai.enabled = case["enabled"].as_bool().unwrap();
        settings.ai.provider = provider(case["provider"].as_str().unwrap());
        settings.ai.endpoint = case["endpoint"].as_str().unwrap().to_string();
        assert_eq!(
            may_contact_network(&settings),
            case["mayContact"].as_bool().unwrap(),
            "{name}"
        );
        match authorize(&settings, case["sensitive"].as_bool().unwrap()) {
            Authorization::Denied(message) => {
                assert_eq!(message, case["denied"].as_str().unwrap(), "{name}")
            }
            Authorization::Allowed { endpoint, .. } => {
                assert_eq!(
                    endpoint,
                    case["allowedEndpoint"].as_str().unwrap(),
                    "{name}"
                );
            }
        }
    }
}

fn hash_cases(value: &Value) {
    for case in value.as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let hex = if let Some(text) = case.get("clipText").and_then(|item| item.as_str()) {
            clip_hash(Some(text), None, &[])
        } else if let Some(text) = case.get("text").and_then(|item| item.as_str()) {
            sha256_hex(text.as_bytes())
        } else {
            sha256_hex(b"")
        };
        assert_eq!(hex, case["hex"].as_str().unwrap(), "{name}");
    }
}

fn history_cases(value: &Value) {
    for case in value.as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let clips = history_clips(case["clips"].as_array().unwrap());
        let kind = case.get("kind").and_then(|item| item.as_str()).map(kind);
        let filtered = filter_history(&clips, case["search"].as_str().unwrap(), kind);
        let got: Vec<&str> = filtered
            .iter()
            .map(|clip| clip.plain_text.as_deref().unwrap_or(""))
            .collect();
        let expected: Vec<&str> = case["expect"]
            .as_array()
            .unwrap()
            .iter()
            .map(|item| item.as_str().unwrap())
            .collect();
        assert_eq!(got, expected, "{name}");
    }
}

fn retention_cases(value: &Value) {
    for case in value.as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let clips = history_clips(case["clips"].as_array().unwrap());
        let kept = prune(
            &clips,
            case["countLimit"].as_i64().unwrap(),
            case["dayLimit"].as_i64().unwrap(),
            stamp(case["now"].as_str().unwrap()),
        );
        let got: Vec<&str> = kept
            .iter()
            .map(|clip| clip.plain_text.as_deref().unwrap_or(""))
            .collect();
        let expected: Vec<&str> = case["expect"]
            .as_array()
            .unwrap()
            .iter()
            .map(|item| item.as_str().unwrap())
            .collect();
        assert_eq!(got, expected, "{name}");
    }
}

fn history_clips(values: &[Value]) -> Vec<Clip> {
    values
        .iter()
        .enumerate()
        .map(|(index, value)| {
            let mut clip = text_clip(
                &format!("00000000-0000-0000-0000-{index:012x}"),
                value["text"].as_str().unwrap(),
                None,
                stamp(value["updatedAt"].as_str().unwrap()),
                value["pinned"].as_bool().unwrap(),
            );
            if let Some(expires) = value.get("expiresAt").and_then(|item| item.as_str()) {
                clip.expires_at = Some(stamp(expires));
            }
            clip
        })
        .collect()
}

fn text_clip(
    id: &str,
    text: &str,
    source: Option<&str>,
    at: chrono::DateTime<Utc>,
    pinned: bool,
) -> Clip {
    let classification = classify(&ClipInput {
        plain_text: Some(text.to_string()),
        ..ClipInput::default()
    });
    Clip {
        id: Uuid::parse_str(id).unwrap(),
        created_at: at,
        updated_at: at,
        source_app_name: source.map(|item| item.to_string()),
        source_bundle_id: None,
        plain_text: Some(text.to_string()),
        html: None,
        url_string: None,
        image_relative_path: None,
        file_paths: Vec::new(),
        classification,
        pinned,
        content_hash: clip_hash(Some(text), None, &[]),
        expires_at: None,
    }
}

fn store_cases(value: &Value) {
    for case in value.as_array().unwrap() {
        let name = case["name"].as_str().unwrap();
        let root = std::env::temp_dir().join(format!("active-clipboard-{name}-{}", Uuid::new_v4()));
        let store = AppStore::open(&root).unwrap();
        let mut settings = AppSettings::default();
        if let Some(count) = case.get("retentionCount").and_then(|item| item.as_i64()) {
            settings.retention_count = count;
        }
        if let Some(days) = case.get("retentionDays").and_then(|item| item.as_i64()) {
            settings.retention_days = days;
        }
        store.save_settings(&settings).unwrap();
        for step in case["steps"].as_array().unwrap() {
            run_step(&store, &mut settings, step, name);
        }
        let _ = fs::remove_dir_all(root);
    }
    let _ = json!(null);
}

fn run_step(store: &AppStore, settings: &mut AppSettings, step: &Value, name: &str) {
    match step["op"].as_str().unwrap() {
        "ingest" => {
            let now = stamp(step["now"].as_str().unwrap());
            let draft = ClipDraft {
                plain_text: opt_str(step, "plainText"),
                source_app_name: opt_str(step, "sourceAppName"),
                source_bundle_id: opt_str(step, "sourceBundleID"),
                pasteboard_types: step
                    .get("pasteboardTypes")
                    .and_then(|item| item.as_array())
                    .map(|items| {
                        items
                            .iter()
                            .map(|item| item.as_str().unwrap().to_string())
                            .collect()
                    })
                    .unwrap_or_default(),
                file_paths: step
                    .get("filePaths")
                    .and_then(|item| item.as_array())
                    .map(|items| {
                        items
                            .iter()
                            .map(|item| item.as_str().unwrap().to_string())
                            .collect()
                    })
                    .unwrap_or_default(),
                ..ClipDraft::default()
            };
            let result = store.ingest(&draft, settings, now).unwrap();
            match result {
                IngestResult::Rejected(reason) => {
                    assert_eq!(step["kind"].as_str().unwrap(), "rejected", "{name}");
                    assert_eq!(reason.as_str(), step["reason"].as_str().unwrap(), "{name}");
                }
                IngestResult::IgnoredEmpty => {
                    assert_eq!(step["kind"].as_str().unwrap(), "ignoredEmpty", "{name}")
                }
                IngestResult::Stored(clip) => {
                    assert_eq!(step["kind"].as_str().unwrap(), "stored", "{name}");
                    assert_clip(&clip, step, name);
                }
                IngestResult::Refreshed(clip) => {
                    assert_eq!(step["kind"].as_str().unwrap(), "refreshed", "{name}");
                    assert_clip(&clip, step, name);
                    if let Some(source) = step.get("sourceAppName").and_then(|item| item.as_str()) {
                        assert_eq!(clip.source_app_name.as_deref(), Some(source), "{name}");
                    }
                }
            }
        }
        "count" => {
            let clips = store.load_clips(stamp(step["now"].as_str().unwrap()));
            assert_eq!(
                clips.len() as i64,
                step["expect"].as_i64().unwrap(),
                "{name}"
            );
        }
        "pin" => {
            let now = stamp(step["now"].as_str().unwrap());
            let clips = store.load_clips(now);
            let clip = clips
                .iter()
                .find(|clip| {
                    clip.plain_text.as_deref() == Some(step["plainText"].as_str().unwrap())
                })
                .unwrap();
            store
                .set_pinned(clip.id, step["pinned"].as_bool().unwrap(), now)
                .unwrap();
        }
        "order" => {
            let clips = store.load_clips(stamp(step["now"].as_str().unwrap()));
            let got: Vec<&str> = clips
                .iter()
                .map(|clip| clip.plain_text.as_deref().unwrap_or(""))
                .collect();
            let expected: Vec<&str> = step["plainTexts"]
                .as_array()
                .unwrap()
                .iter()
                .map(|item| item.as_str().unwrap())
                .collect();
            assert_eq!(got, expected, "{name}");
        }
        "saveDefaultSettings" => {
            *settings = AppSettings::default();
            store.save_settings(settings).unwrap();
        }
        "stripSettings" => {
            let path = store.root.join("settings.json");
            let mut object: serde_json::Map<String, Value> =
                serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
            for key in step["keys"].as_array().unwrap() {
                object.remove(key.as_str().unwrap());
            }
            fs::write(path, serde_json::to_vec_pretty(&object).unwrap()).unwrap();
        }
        "mergeSettings" => {
            let path = store.root.join("settings.json");
            let mut object: serde_json::Map<String, Value> =
                serde_json::from_slice(&fs::read(&path).unwrap()).unwrap();
            for (key, value) in step.as_object().unwrap() {
                if key != "op" {
                    object.insert(key.clone(), value.clone());
                }
            }
            fs::write(path, serde_json::to_vec_pretty(&object).unwrap()).unwrap();
        }
        "expectSettings" => {
            let loaded = store.load_settings();
            assert_eq!(
                loaded.successful_paste_count,
                step["successfulPasteCount"].as_i64().unwrap(),
                "{name}"
            );
            assert_eq!(
                loaded.tip_nudge_dismissed_forever,
                step["tipNudgeDismissedForever"].as_bool().unwrap(),
                "{name}"
            );
            assert_eq!(
                loaded.retention_count,
                step["retentionCount"].as_i64().unwrap(),
                "{name}"
            );
            assert_eq!(
                loaded.hotkey.display,
                step["hotkeyDisplay"].as_str().unwrap(),
                "{name}"
            );
            assert!(loaded.first_launch_at.is_none(), "{name}");
        }
        "seed" => store
            .seed_sample_snippet_if_empty(stamp(step["now"].as_str().unwrap()))
            .unwrap(),
        "snippetTitles" => {
            let loaded = store.load_snippets(stamp("2026-10-16T15:04:00Z"));
            let titles: Vec<&str> = loaded
                .snippets
                .iter()
                .map(|snippet| snippet.title.as_str())
                .collect();
            let expected: Vec<&str> = step["titles"]
                .as_array()
                .unwrap()
                .iter()
                .map(|item| item.as_str().unwrap())
                .collect();
            assert_eq!(titles, expected, "{name}");
            assert!(loaded.errors.is_empty(), "{name}");
        }
        other => panic!("unknown op {other}"),
    }
}

fn assert_clip(clip: &Clip, step: &Value, name: &str) {
    if let Some(primary) = step.get("primary").and_then(|item| item.as_str()) {
        assert_eq!(clip.classification.primary.as_str(), primary, "{name}");
    }
    if let Some(sensitive) = step.get("sensitive").and_then(|item| item.as_bool()) {
        assert_eq!(clip.classification.is_sensitive, sensitive, "{name}");
    }
}
