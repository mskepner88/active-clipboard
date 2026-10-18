use chrono::{DateTime, FixedOffset, Utc};
use std::collections::BTreeMap;
use uuid::Uuid;

use crate::model::{Clip, ContextPack, HandoffSection, PackItem, PackTemplate};

#[derive(Debug, Clone, Copy)]
pub struct PackRenderOptions {
    pub time_zone_offset_seconds: i32,
    pub include_empty_sections: bool,
}

impl Default for PackRenderOptions {
    fn default() -> Self {
        Self {
            time_zone_offset_seconds: 0,
            include_empty_sections: true,
        }
    }
}

pub struct PackBuilder;

impl PackBuilder {
    pub fn item(clip: &Clip, section: Option<HandoffSection>) -> PackItem {
        let preview = clip.menu_title().trim().to_string();
        let title = if preview.is_empty() {
            clip.classification.primary.label().to_string()
        } else {
            preview.chars().take(80).collect()
        };
        let body = if clip.classification.is_sensitive {
            "[sensitive clip omitted]".to_string()
        } else if let Some(text) = clip
            .plain_text
            .as_deref()
            .map(str::trim)
            .filter(|text| !text.is_empty())
        {
            text.to_string()
        } else if let Some(url) = clip.url_string.as_deref().filter(|url| !url.is_empty()) {
            url.to_string()
        } else if !clip.file_paths.is_empty() {
            clip.file_paths.join("\n")
        } else if clip.image_relative_path.is_some() {
            "[image]".to_string()
        } else {
            String::new()
        };
        PackItem {
            id: clip.id,
            title,
            body,
            source_app: clip.source_app_name.clone(),
            captured_at: Some(clip.created_at),
            section,
        }
    }

    pub fn make(
        title: &str,
        template: PackTemplate,
        clips: &[Clip],
        sections: &[(Uuid, HandoffSection)],
        notes: &str,
        now: DateTime<Utc>,
        id: Uuid,
    ) -> ContextPack {
        ContextPack {
            id,
            title: title.to_string(),
            template,
            items: clips
                .iter()
                .map(|clip| {
                    let section = sections
                        .iter()
                        .find(|(clip_id, _)| *clip_id == clip.id)
                        .map(|(_, section)| *section);
                    Self::item(clip, section)
                })
                .collect(),
            notes: notes.to_string(),
            created_at: now,
            updated_at: now,
        }
    }
}

pub fn render_pack(pack: &ContextPack, options: PackRenderOptions) -> String {
    match pack.template {
        PackTemplate::PlainBundle => render_plain(pack, options),
        PackTemplate::HandoffTaskRecord => render_handoff(pack, options),
    }
}

pub fn format_timestamp(date: DateTime<Utc>, offset_seconds: i32) -> String {
    let offset = FixedOffset::east_opt(offset_seconds).unwrap_or(FixedOffset::east_opt(0).unwrap());
    let local = date.with_timezone(&offset);
    format!(
        "{} {}",
        local.format("%Y-%m-%d %H:%M"),
        zone_abbr(offset_seconds)
    )
}

pub fn zone_abbr(offset_seconds: i32) -> String {
    if offset_seconds == 0 {
        return "GMT".to_string();
    }
    let sign = if offset_seconds > 0 { '+' } else { '-' };
    let abs = offset_seconds.abs();
    let hours = abs / 3600;
    let mins = (abs % 3600) / 60;
    if mins == 0 {
        format!("GMT{sign}{hours}")
    } else {
        format!("GMT{sign}{hours}:{mins:02}")
    }
}

fn render_plain(pack: &ContextPack, options: PackRenderOptions) -> String {
    let mut lines = vec![format!("# {}", pack.title), String::new()];
    let notes = pack.notes.trim();
    if !notes.is_empty() {
        lines.push(notes.to_string());
        lines.push(String::new());
    }
    for item in &pack.items {
        lines.push(format!("## {}", item.title));
        lines.push(String::new());
        if let Some(meta) = meta_line(item, options) {
            lines.push(meta);
            lines.push(String::new());
        }
        lines.push(item.body.trim().to_string());
        lines.push(String::new());
    }
    finish(lines)
}

fn render_handoff(pack: &ContextPack, options: PackRenderOptions) -> String {
    let mut lines = vec![format!("# {}", pack.title), String::new()];
    let notes = pack.notes.trim();
    if !notes.is_empty() {
        lines.push(notes.to_string());
        lines.push(String::new());
    }
    let mut grouped: BTreeMap<HandoffSection, Vec<&PackItem>> = BTreeMap::new();
    for item in &pack.items {
        let section = item.section.unwrap_or(HandoffSection::Sources);
        grouped.entry(section).or_default().push(item);
    }
    for section in HandoffSection::ALL {
        let items = grouped
            .get(&section)
            .map(|items| items.as_slice())
            .unwrap_or(&[]);
        if items.is_empty() && !options.include_empty_sections {
            continue;
        }
        lines.push(format!("## {}", section.heading()));
        lines.push(String::new());
        if items.is_empty() {
            lines.push("_None provided._".to_string());
            lines.push(String::new());
            continue;
        }
        let show_item_heading = section == HandoffSection::Sources || items.len() > 1;
        for item in items {
            if show_item_heading {
                lines.push(format!("### {}", item.title));
                lines.push(String::new());
            }
            if let Some(meta) = meta_line(item, options) {
                lines.push(meta);
                lines.push(String::new());
            }
            lines.push(item.body.trim().to_string());
            lines.push(String::new());
        }
    }
    finish(lines)
}

fn meta_line(item: &PackItem, options: PackRenderOptions) -> Option<String> {
    let mut bits = Vec::new();
    if let Some(source) = item
        .source_app
        .as_deref()
        .filter(|source| !source.is_empty())
    {
        bits.push(source.to_string());
    }
    if let Some(captured) = item.captured_at {
        bits.push(format_timestamp(captured, options.time_zone_offset_seconds));
    }
    if bits.is_empty() {
        None
    } else {
        Some(format!("_{}_", bits.join(" · ")))
    }
}

fn finish(lines: Vec<String>) -> String {
    let mut text = lines.join("\n");
    while text.ends_with("\n\n") {
        text.pop();
    }
    if !text.ends_with('\n') {
        text.push('\n');
    }
    text
}
