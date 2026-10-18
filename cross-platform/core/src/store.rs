use std::fs;
use std::path::{Path, PathBuf};

use chrono::{DateTime, Utc};
use serde::Serialize;
use uuid::Uuid;

use crate::classify::classify;
use crate::hashutil::clip_hash;
use crate::history::{prune, sort_clips};
use crate::model::{AppSettings, Clip, ClipDraft, ContextPack, Snippet};
use crate::privacy::{expires_at, verdict, PrivacyRejection, PrivacyVerdict};
use crate::snippet::{SnippetFilenames, SnippetMarkdown};

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum IngestResult {
    Rejected(PrivacyRejection),
    IgnoredEmpty,
    Stored(Clip),
    Refreshed(Clip),
}

#[derive(Debug, Clone)]
pub struct SnippetLoad {
    pub snippets: Vec<Snippet>,
    pub errors: Vec<String>,
}

pub struct AppStore {
    pub root: PathBuf,
}

impl AppStore {
    pub fn open(root: impl Into<PathBuf>) -> Result<Self, String> {
        let root = root.into();
        fs::create_dir_all(&root).map_err(|error| error.to_string())?;
        fs::create_dir_all(root.join("images")).map_err(|error| error.to_string())?;
        fs::create_dir_all(root.join("snippets")).map_err(|error| error.to_string())?;
        fs::create_dir_all(root.join("packs")).map_err(|error| error.to_string())?;
        Ok(Self { root })
    }

    pub fn default_root() -> PathBuf {
        #[cfg(windows)]
        {
            if let Ok(appdata) = std::env::var("APPDATA") {
                return PathBuf::from(appdata).join("ActiveClipboard");
            }
            home_dir()
                .join("AppData")
                .join("Roaming")
                .join("ActiveClipboard")
        }
        #[cfg(not(windows))]
        {
            home_dir()
                .join(".local")
                .join("share")
                .join("ActiveClipboard")
        }
    }

    fn history_path(&self) -> PathBuf {
        self.root.join("history.json")
    }
    fn settings_path(&self) -> PathBuf {
        self.root.join("settings.json")
    }
    fn snippets_dir(&self) -> PathBuf {
        self.root.join("snippets")
    }
    fn packs_dir(&self) -> PathBuf {
        self.root.join("packs")
    }
    fn images_dir(&self) -> PathBuf {
        self.root.join("images")
    }

    pub fn load_settings(&self) -> AppSettings {
        let Ok(data) = fs::read(self.settings_path()) else {
            return AppSettings::default();
        };
        serde_json::from_slice(&data).unwrap_or_default()
    }

    pub fn save_settings(&self, settings: &AppSettings) -> Result<(), String> {
        write_json(&self.settings_path(), settings)
    }

    pub fn load_clips(&self, now: DateTime<Utc>) -> Vec<Clip> {
        let Ok(data) = fs::read(self.history_path()) else {
            return Vec::new();
        };
        let decoded: Vec<Clip> = match serde_json::from_slice(&data) {
            Ok(clips) => clips,
            Err(_) => return Vec::new(),
        };
        let fresh: Vec<Clip> = decoded
            .iter()
            .filter(|clip| match clip.expires_at {
                Some(expires) => expires > now,
                None => true,
            })
            .cloned()
            .collect();
        if fresh.len() != decoded.len() {
            let _ = self.save_clips(&fresh);
            self.remove_orphan_images(&fresh);
        }
        sort_clips(&fresh)
    }

    pub fn save_clips(&self, clips: &[Clip]) -> Result<(), String> {
        write_json(&self.history_path(), &sort_clips(clips))
    }

    pub fn ingest(
        &self,
        draft: &ClipDraft,
        settings: &AppSettings,
        now: DateTime<Utc>,
    ) -> Result<IngestResult, String> {
        if let PrivacyVerdict::Reject(reason) = verdict(draft, &settings.privacy) {
            return Ok(IngestResult::Rejected(reason));
        }
        let text = draft.plain_text.clone().or(draft.url_string.clone());
        let has_image = draft
            .image_data
            .as_ref()
            .is_some_and(|data| !data.is_empty());
        let has_files = !draft.file_paths.is_empty();
        let has_text = text
            .as_deref()
            .is_some_and(|value| !value.trim().is_empty());
        if !has_image && !has_files && !has_text {
            return Ok(IngestResult::IgnoredEmpty);
        }
        let classification = classify(&draft.input());
        let sensitive = classification.is_sensitive;
        let hash = clip_hash(
            text.as_deref(),
            draft.image_data.as_deref(),
            &draft.file_paths,
        );
        let mut clips = self.load_clips(now);
        if let Some(index) = clips.iter().position(|clip| clip.content_hash == hash) {
            let existing_id = clips[index].id;
            clips[index].updated_at = now;
            if let Some(name) = &draft.source_app_name {
                clips[index].source_app_name = Some(name.clone());
            }
            if let Some(bundle) = &draft.source_bundle_id {
                clips[index].source_bundle_id = Some(bundle.clone());
            }
            clips[index].classification = classification;
            clips[index].expires_at = expires_at(now, sensitive, &settings.privacy);
            clips = prune(
                &clips,
                settings.retention_count,
                settings.retention_days,
                now,
            );
            self.save_clips(&clips)?;
            if let Some(updated) = clips.into_iter().find(|clip| clip.id == existing_id) {
                return Ok(IngestResult::Refreshed(updated));
            }
            return Ok(IngestResult::IgnoredEmpty);
        }
        let id = Uuid::new_v4();
        let image_path =
            if let Some(data) = draft.image_data.as_ref().filter(|data| !data.is_empty()) {
                Some(self.write_image(data, id)?)
            } else {
                None
            };
        let clip = Clip {
            id,
            created_at: now,
            updated_at: now,
            source_app_name: draft.source_app_name.clone(),
            source_bundle_id: draft.source_bundle_id.clone(),
            plain_text: draft.plain_text.clone(),
            html: draft.html.clone(),
            url_string: draft.url_string.clone(),
            image_relative_path: image_path,
            file_paths: draft.file_paths.clone(),
            classification,
            pinned: false,
            content_hash: hash,
            expires_at: expires_at(now, sensitive, &settings.privacy),
        };
        clips.push(clip);
        clips = prune(
            &clips,
            settings.retention_count,
            settings.retention_days,
            now,
        );
        self.save_clips(&clips)?;
        self.remove_orphan_images(&clips);
        if let Some(stored) = clips.into_iter().find(|clip| clip.id == id) {
            Ok(IngestResult::Stored(stored))
        } else {
            Ok(IngestResult::IgnoredEmpty)
        }
    }

    pub fn set_pinned(
        &self,
        id: Uuid,
        pinned: bool,
        now: DateTime<Utc>,
    ) -> Result<Option<Clip>, String> {
        let mut clips = self.load_clips(now);
        let Some(index) = clips.iter().position(|clip| clip.id == id) else {
            return Ok(None);
        };
        clips[index].pinned = pinned;
        clips[index].updated_at = now;
        let updated = clips[index].clone();
        self.save_clips(&clips)?;
        Ok(Some(updated))
    }

    pub fn apply_retention(
        &self,
        settings: &AppSettings,
        now: DateTime<Utc>,
    ) -> Result<(), String> {
        let clips = self.load_clips(now);
        let pruned = prune(
            &clips,
            settings.retention_count,
            settings.retention_days,
            now,
        );
        self.save_clips(&pruned)?;
        self.remove_orphan_images(&pruned);
        Ok(())
    }

    pub fn delete_clip(&self, id: Uuid, now: DateTime<Utc>) -> Result<(), String> {
        let mut clips = self.load_clips(now);
        if let Some(clip) = clips.iter().find(|clip| clip.id == id) {
            if let Some(relative) = &clip.image_relative_path {
                let _ = fs::remove_file(self.root.join(relative));
            }
        }
        clips.retain(|clip| clip.id != id);
        self.save_clips(&clips)
    }

    pub fn load_image(&self, relative: &str) -> Option<Vec<u8>> {
        fs::read(self.root.join(relative)).ok()
    }

    fn write_image(&self, data: &[u8], id: Uuid) -> Result<String, String> {
        let relative = format!("images/{}.png", id.to_string().to_ascii_uppercase());
        fs::write(self.root.join(&relative), data).map_err(|error| error.to_string())?;
        Ok(relative)
    }

    fn remove_orphan_images(&self, clips: &[Clip]) {
        let keep: Vec<String> = clips
            .iter()
            .filter_map(|clip| clip.image_relative_path.clone())
            .collect();
        let Ok(entries) = fs::read_dir(self.images_dir()) else {
            return;
        };
        for entry in entries.flatten() {
            let name = entry.file_name();
            let relative = format!("images/{}", name.to_string_lossy());
            if !keep.iter().any(|item| item == &relative) {
                let _ = fs::remove_file(entry.path());
            }
        }
    }

    pub fn load_snippets(&self, now: DateTime<Utc>) -> SnippetLoad {
        let Ok(entries) = fs::read_dir(self.snippets_dir()) else {
            return SnippetLoad {
                snippets: Vec::new(),
                errors: Vec::new(),
            };
        };
        let mut snippets = Vec::new();
        let mut errors = Vec::new();
        for entry in entries.flatten() {
            let path = entry.path();
            if path
                .extension()
                .and_then(|ext| ext.to_str())
                .unwrap_or("")
                .to_lowercase()
                != "md"
            {
                continue;
            }
            let name = entry.file_name().to_string_lossy().to_string();
            match fs::read(&path) {
                Ok(bytes) => match String::from_utf8(bytes) {
                    Ok(text) => snippets.push(SnippetMarkdown::parse(&text, &name, now)),
                    Err(_) => errors.push(format!("{name} is not UTF-8 text")),
                },
                Err(_) => errors.push(format!("{name} is not UTF-8 text")),
            }
        }
        snippets.sort_by(|left, right| {
            right
                .updated_at
                .cmp(&left.updated_at)
                .then(left.title.to_lowercase().cmp(&right.title.to_lowercase()))
        });
        SnippetLoad { snippets, errors }
    }

    pub fn save_snippet(&self, snippet: &Snippet) -> Result<(), String> {
        let existing = self.load_snippets(Utc::now());
        for other in existing.snippets {
            if other.id == snippet.id && other.filename != snippet.filename {
                let _ = fs::remove_file(self.snippets_dir().join(other.filename));
            }
        }
        let path = self.snippets_dir().join(&snippet.filename);
        fs::write(path, SnippetMarkdown::serialize(snippet)).map_err(|error| error.to_string())
    }

    pub fn delete_snippet(&self, id: Uuid) -> Result<(), String> {
        let existing = self.load_snippets(Utc::now());
        for snippet in existing.snippets {
            if snippet.id == id {
                fs::remove_file(self.snippets_dir().join(snippet.filename))
                    .map_err(|error| error.to_string())?;
            }
        }
        Ok(())
    }

    pub fn seed_sample_snippet_if_empty(&self, now: DateTime<Utc>) -> Result<(), String> {
        let existing = self.load_snippets(now);
        if !existing.snippets.is_empty() || !existing.errors.is_empty() {
            return Ok(());
        }
        let id = Uuid::new_v4();
        let snippet = Snippet {
            id,
            title: "Task handoff".to_string(),
            body: "Requester: {{requester}}\nDesired outcome: {{outcome}}\n\nClipboard context:\n{{clipboard}}\n\nDate: {{date}}".to_string(),
            tags: vec!["handoff".into(), "prompt".into()],
            notes: "Use when carrying a task between AI tools. Fill the variables, then paste.".into(),
            created_at: now,
            updated_at: now,
            filename: SnippetFilenames::make("Task handoff", id),
        };
        self.save_snippet(&snippet)
    }

    pub fn load_packs(&self) -> Vec<ContextPack> {
        let Ok(entries) = fs::read_dir(self.packs_dir()) else {
            return Vec::new();
        };
        let mut packs = Vec::new();
        for entry in entries.flatten() {
            let path = entry.path();
            if path
                .extension()
                .and_then(|ext| ext.to_str())
                .unwrap_or("")
                .to_lowercase()
                != "json"
            {
                continue;
            }
            if let Ok(data) = fs::read(&path) {
                if let Ok(pack) = serde_json::from_slice::<ContextPack>(&data) {
                    packs.push(pack);
                }
            }
        }
        packs.sort_by(|left, right| right.updated_at.cmp(&left.updated_at));
        packs
    }

    pub fn save_pack(&self, pack: &ContextPack) -> Result<(), String> {
        let path = self
            .packs_dir()
            .join(format!("{}.json", pack.id.to_string().to_ascii_uppercase()));
        write_json(&path, pack)
    }

    pub fn delete_pack(&self, id: Uuid) -> Result<(), String> {
        let path = self
            .packs_dir()
            .join(format!("{}.json", id.to_string().to_ascii_uppercase()));
        if path.exists() {
            fs::remove_file(path).map_err(|error| error.to_string())?;
        }
        Ok(())
    }
}

fn write_json<T: Serialize>(path: &Path, value: &T) -> Result<(), String> {
    let mut bytes = serde_json::to_vec_pretty(value).map_err(|error| error.to_string())?;
    bytes.push(b'\n');
    fs::write(path, bytes).map_err(|error| error.to_string())
}

fn home_dir() -> PathBuf {
    if let Ok(home) = std::env::var("HOME") {
        return PathBuf::from(home);
    }
    if let Ok(profile) = std::env::var("USERPROFILE") {
        return PathBuf::from(profile);
    }
    PathBuf::from(".")
}
