use chrono::{DateTime, FixedOffset, Utc};
use uuid::Uuid;

use crate::model::{format_stamp, parse_stamp, Clip, Snippet};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SnippetVariable {
    pub name: String,
    pub is_built_in: bool,
}

#[derive(Debug, Clone)]
pub struct SnippetContext {
    pub clipboard: String,
    pub selection: String,
    pub date: DateTime<Utc>,
    pub time_zone_offset_seconds: i32,
    pub values: Vec<(String, String)>,
}

impl Default for SnippetContext {
    fn default() -> Self {
        Self {
            clipboard: String::new(),
            selection: String::new(),
            date: Utc::now(),
            time_zone_offset_seconds: 0,
            values: Vec::new(),
        }
    }
}

const BUILTINS: &[&str] = &["clipboard", "date", "selection"];

pub struct SnippetEngine;

impl SnippetEngine {
    pub fn variables(template: &str) -> Vec<SnippetVariable> {
        let mut seen = Vec::new();
        let mut ordered = Vec::new();
        for name in scan_names(template) {
            if seen.iter().any(|existing: &String| existing == &name) {
                continue;
            }
            seen.push(name.clone());
            ordered.push(SnippetVariable {
                name: name.clone(),
                is_built_in: BUILTINS.contains(&name.as_str()),
            });
        }
        ordered
    }

    pub fn user_variables(template: &str) -> Vec<SnippetVariable> {
        Self::variables(template)
            .into_iter()
            .filter(|variable| !variable.is_built_in)
            .collect()
    }
}

pub fn render_snippet(template: &str, context: &SnippetContext) -> String {
    let chars: Vec<char> = template.chars().collect();
    let mut out = String::new();
    let mut index = 0;
    while index < chars.len() {
        if is_variable_open(&chars, index) {
            if let Some((name, next)) = read_variable(&chars, index) {
                if let Some(value) = value_for(&name, context) {
                    out.push_str(&value);
                } else {
                    out.extend(chars[index..next].iter().copied());
                }
                index = next;
                continue;
            }
        }
        out.push(chars[index]);
        index += 1;
    }
    out
}

fn value_for(name: &str, context: &SnippetContext) -> Option<String> {
    if let Some((_, value)) = context.values.iter().find(|(key, _)| key == name) {
        return Some(value.clone());
    }
    match name {
        "clipboard" => Some(context.clipboard.clone()),
        "selection" => Some(context.selection.clone()),
        "date" => Some(format_date(context.date, context.time_zone_offset_seconds)),
        _ => None,
    }
}

pub fn format_date(date: DateTime<Utc>, offset_seconds: i32) -> String {
    let offset = FixedOffset::east_opt(offset_seconds).unwrap_or(FixedOffset::east_opt(0).unwrap());
    date.with_timezone(&offset).format("%Y-%m-%d").to_string()
}

fn is_variable_open(chars: &[char], index: usize) -> bool {
    if index + 1 >= chars.len() || chars[index] != '{' || chars[index + 1] != '{' {
        return false;
    }
    !(index > 0 && chars[index - 1] == '{')
}

fn read_variable(chars: &[char], index: usize) -> Option<(String, usize)> {
    let mut cursor = index + 2;
    while cursor < chars.len() && chars[cursor].is_whitespace() {
        cursor += 1;
    }
    let start = cursor;
    if cursor >= chars.len() || !is_name_start(chars[cursor]) {
        return None;
    }
    cursor += 1;
    while cursor < chars.len() && is_name_continue(chars[cursor]) {
        cursor += 1;
    }
    let name: String = chars[start..cursor].iter().collect();
    while cursor < chars.len() && chars[cursor].is_whitespace() {
        cursor += 1;
    }
    if cursor + 1 < chars.len() && chars[cursor] == '}' && chars[cursor + 1] == '}' {
        Some((name, cursor + 2))
    } else {
        None
    }
}

fn is_name_start(ch: char) -> bool {
    ch.is_ascii_alphabetic() || ch == '_'
}

fn is_name_continue(ch: char) -> bool {
    ch.is_ascii_alphanumeric() || ch == '_'
}

fn scan_names(template: &str) -> Vec<String> {
    let chars: Vec<char> = template.chars().collect();
    let mut names = Vec::new();
    let mut index = 0;
    while index < chars.len() {
        if is_variable_open(&chars, index) {
            if let Some((name, next)) = read_variable(&chars, index) {
                names.push(name);
                index = next;
                continue;
            }
        }
        index += 1;
    }
    names
}

pub struct SnippetFilenames;

impl SnippetFilenames {
    pub fn make(title: &str, id: Uuid) -> String {
        let mut slug = String::new();
        let mut pending_dash = false;
        for ch in title.to_lowercase().chars() {
            if ch.is_alphanumeric() {
                if pending_dash && !slug.is_empty() {
                    slug.push('-');
                }
                pending_dash = false;
                slug.push(ch);
            } else {
                pending_dash = true;
            }
        }
        let trimmed = slug.trim_matches('-');
        let base: String = if trimmed.is_empty() {
            "snippet".to_string()
        } else {
            trimmed.chars().take(40).collect()
        };
        let short = id.to_string().to_ascii_lowercase();
        let short = &short[..8];
        format!("{base}-{short}.md")
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum SnippetPromotion {
    RefusedSensitive,
    Snippet(Snippet),
}

pub fn promote(clip: &Clip, now: DateTime<Utc>, id: Uuid) -> SnippetPromotion {
    if clip.classification.is_sensitive {
        return SnippetPromotion::RefusedSensitive;
    }
    let raw = clip
        .plain_text
        .clone()
        .or_else(|| clip.url_string.clone())
        .unwrap_or_else(|| clip.file_paths.join("\n"));
    let first_line = raw.split(['\n', '\r']).next().unwrap_or("");
    let mut title = first_line.trim().to_string();
    if title.chars().count() > 60 {
        title = title
            .chars()
            .take(60)
            .collect::<String>()
            .trim()
            .to_string();
    }
    if title.is_empty() {
        title = "Snippet".to_string();
    }
    let filename = SnippetFilenames::make(&title, id);
    SnippetPromotion::Snippet(Snippet {
        id,
        title,
        body: raw,
        tags: clip
            .classification
            .tags
            .iter()
            .map(|tag| tag.label().to_string())
            .collect(),
        notes: "Promoted from the clipboard.".to_string(),
        created_at: now,
        updated_at: now,
        filename,
    })
}

pub struct SnippetMarkdown;

impl SnippetMarkdown {
    pub fn serialize(snippet: &Snippet) -> String {
        let lines = [
            "---".to_string(),
            format!("id: {}", snippet.id.to_string().to_ascii_uppercase()),
            format!("title: {}", yaml_scalar(&snippet.title)),
            format!(
                "tags: [{}]",
                snippet
                    .tags
                    .iter()
                    .map(|tag| yaml_scalar(tag))
                    .collect::<Vec<_>>()
                    .join(", ")
            ),
            format!("notes: {}", yaml_scalar(&snippet.notes)),
            format!("created: {}", format_stamp(snippet.created_at)),
            format!("updated: {}", format_stamp(snippet.updated_at)),
            "---".to_string(),
            String::new(),
            snippet.body.clone(),
        ];
        let mut text = lines.join("\n");
        if !text.ends_with('\n') {
            text.push('\n');
        }
        text
    }

    pub fn parse(text: &str, filename: &str, now: DateTime<Utc>) -> Snippet {
        let normalized = text.replace("\r\n", "\n").replace('\r', "\n");
        let (header, mut body) = if let Some(rest) = normalized.strip_prefix("---\n") {
            if let Some(close) = rest.find("\n---\n") {
                let header = rest[..close].to_string();
                let mut body = rest[close + "\n---\n".len()..].to_string();
                if body.starts_with('\n') {
                    body.remove(0);
                }
                (Some(header), body)
            } else {
                (None, normalized)
            }
        } else {
            (None, normalized)
        };
        if body.ends_with('\n') {
            body.pop();
        }
        let mut fields = std::collections::BTreeMap::new();
        if let Some(header) = header {
            for line in header.split('\n') {
                let Some((key, value)) = line.split_once(':') else {
                    continue;
                };
                let key = key.trim();
                let value = value.trim();
                if !key.is_empty() {
                    fields.insert(key.to_string(), value.to_string());
                }
            }
        }
        let id = fields
            .get("id")
            .and_then(|raw| Uuid::parse_str(raw).ok())
            .unwrap_or_else(Uuid::new_v4);
        let title = fields
            .get("title")
            .map(|raw| parse_scalar(raw))
            .unwrap_or_else(|| default_title(filename));
        let notes = fields
            .get("notes")
            .map(|raw| parse_scalar(raw))
            .unwrap_or_default();
        let tags = fields
            .get("tags")
            .map(|raw| parse_list(raw))
            .unwrap_or_default();
        let created = fields
            .get("created")
            .and_then(|raw| parse_stamp(raw).ok())
            .unwrap_or(now);
        let updated = fields
            .get("updated")
            .and_then(|raw| parse_stamp(raw).ok())
            .unwrap_or(created);
        Snippet {
            id,
            title,
            body,
            tags,
            notes,
            created_at: created,
            updated_at: updated,
            filename: filename.to_string(),
        }
    }
}

fn default_title(filename: &str) -> String {
    let base = filename
        .rsplit_once('.')
        .map(|(name, _)| name)
        .unwrap_or(filename);
    if base.is_empty() {
        "Snippet".to_string()
    } else {
        base.to_string()
    }
}

pub fn yaml_scalar(value: &str) -> String {
    serde_json::to_string(value).unwrap_or_else(|_| "\"\"".to_string())
}

fn parse_scalar(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.starts_with('"') {
        if let Ok(value) = serde_json::from_str::<String>(trimmed) {
            return value;
        }
    }
    trimmed.to_string()
}

fn parse_list(raw: &str) -> Vec<String> {
    let trimmed = raw.trim();
    if !(trimmed.starts_with('[') && trimmed.ends_with(']')) {
        return if trimmed.is_empty() {
            Vec::new()
        } else {
            vec![parse_scalar(trimmed)]
        };
    }
    let inner = &trimmed[1..trimmed.len() - 1];
    if inner.trim().is_empty() {
        return Vec::new();
    }
    let mut items = Vec::new();
    let mut current = String::new();
    let mut in_quotes = false;
    let mut escaped = false;
    for character in inner.chars() {
        if escaped {
            current.push(character);
            escaped = false;
            continue;
        }
        if character == '\\' && in_quotes {
            current.push(character);
            escaped = true;
            continue;
        }
        if character == '"' {
            current.push(character);
            in_quotes = !in_quotes;
            continue;
        }
        if character == ',' && !in_quotes {
            let piece = current.trim();
            if !piece.is_empty() {
                items.push(parse_scalar(piece));
            }
            current.clear();
            continue;
        }
        current.push(character);
    }
    let piece = current.trim();
    if !piece.is_empty() {
        items.push(parse_scalar(piece));
    }
    items
}
