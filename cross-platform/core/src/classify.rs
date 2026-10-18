use std::collections::BTreeMap;

use crate::model::{Classification, ClipInput, ClipKind};
use crate::privacy::{covered_utf16, detect_secrets};
use crate::text::{contains, first_match, whole};

fn push_tag(tags: &mut Vec<ClipKind>, kind: ClipKind) {
    if !tags.contains(&kind) {
        tags.push(kind);
    }
}

pub fn classify(input: &ClipInput) -> Classification {
    let text = meaningful_text(input);
    let mut tags = Vec::new();
    let mut language: Option<String> = None;
    let mut color_hex = None;

    if input.has_image {
        push_tag(&mut tags, ClipKind::Image);
    }
    if !input.file_paths.is_empty() {
        push_tag(&mut tags, ClipKind::File);
    }

    if let Some(text) = text.as_deref() {
        if let Some(hex) = parse_color(text) {
            push_tag(&mut tags, ClipKind::Color);
            color_hex = Some(hex);
        }
        if is_email(text) {
            push_tag(&mut tags, ClipKind::Email);
        }
        if is_url(text)
            || (input
                .url_string
                .as_ref()
                .is_some_and(|url| !url.is_empty() && text == url))
        {
            push_tag(&mut tags, ClipKind::Url);
        } else if contains_url(text) {
            push_tag(&mut tags, ClipKind::Url);
        }
        if is_phone(text) {
            push_tag(&mut tags, ClipKind::Phone);
        }
        if is_json(text) {
            push_tag(&mut tags, ClipKind::Json);
            push_tag(&mut tags, ClipKind::Code);
            if language.is_none() {
                language = Some("json".to_string());
            }
        }
        if is_file_path(text) {
            push_tag(&mut tags, ClipKind::FilePath);
        }
        if is_date(text) {
            push_tag(&mut tags, ClipKind::Date);
        }
        if is_number(text) {
            push_tag(&mut tags, ClipKind::Number);
        }
        if let Some(fenced) = fence_language(text) {
            push_tag(&mut tags, ClipKind::Code);
            if language.is_none() && !fenced.is_empty() {
                language = Some(fenced);
            }
        }
        let detected = detect_language(text);
        if let Some(detected) = detected.clone() {
            push_tag(&mut tags, ClipKind::Code);
            if language.is_none() || language.as_deref() == Some("json") {
                if language.as_deref() != Some("json") {
                    language = Some(detected.clone());
                }
            }
            if language.is_none() {
                language = Some(detected);
            }
        } else if looks_like_code(text) {
            push_tag(&mut tags, ClipKind::Code);
        }
        if is_markdown(text, language.as_deref().or(detected.as_deref())) {
            push_tag(&mut tags, ClipKind::Markdown);
        }
    }

    let findings = detect_secrets(text.as_deref().unwrap_or(""));
    let sensitive = !findings.is_empty();
    let dominant = is_dominant_secret(text.as_deref(), &findings);
    if sensitive {
        push_tag(&mut tags, ClipKind::Sensitive);
    }

    let structural_empty = tags.iter().all(|tag| *tag == ClipKind::Sensitive);
    if structural_empty && !dominant {
        push_tag(&mut tags, ClipKind::PlainText);
    }

    if input.file_paths.len() == 1 {
        if let Some(text) = text.as_deref() {
            if input.file_paths.iter().any(|path| path == text) {
                push_tag(&mut tags, ClipKind::File);
            }
        }
    }

    let primary = choose_primary(&tags, dominant, text.as_deref(), input);
    if primary == ClipKind::PlainText {
        push_tag(&mut tags, ClipKind::PlainText);
    }

    let ordered: Vec<ClipKind> = ClipKind::ALL
        .into_iter()
        .filter(|kind| tags.contains(kind))
        .collect();
    Classification {
        primary,
        tags: ordered,
        language: if tags.contains(&ClipKind::Code) {
            language
        } else {
            None
        },
        color_hex,
        is_sensitive: sensitive,
        secret_kind: findings.first().map(|finding| finding.kind.clone()),
    }
}

fn meaningful_text(input: &ClipInput) -> Option<String> {
    if let Some(plain) = input.plain_text.as_deref() {
        let trimmed = plain.trim();
        if !trimmed.is_empty() {
            return Some(trimmed.to_string());
        }
    }
    if let Some(url) = input.url_string.as_deref() {
        let trimmed = url.trim();
        if !trimmed.is_empty() {
            return Some(trimmed.to_string());
        }
    }
    None
}

fn choose_primary(
    tags: &[ClipKind],
    dominant_secret: bool,
    text: Option<&str>,
    input: &ClipInput,
) -> ClipKind {
    if dominant_secret {
        return ClipKind::Sensitive;
    }
    if text.is_none() {
        if input.has_image {
            return ClipKind::Image;
        }
        if !input.file_paths.is_empty() {
            return ClipKind::File;
        }
    }
    let whole_url = text.is_some_and(is_url);
    let priority = [
        ClipKind::Email,
        ClipKind::Phone,
        ClipKind::Color,
        ClipKind::Date,
        ClipKind::Number,
        ClipKind::Json,
        ClipKind::Markdown,
        ClipKind::Code,
        ClipKind::FilePath,
        ClipKind::Url,
        ClipKind::File,
        ClipKind::Image,
        ClipKind::PlainText,
    ];
    for kind in priority {
        if tags.contains(&kind) {
            if kind == ClipKind::Url && !whole_url {
                continue;
            }
            return kind;
        }
    }
    ClipKind::PlainText
}

fn is_dominant_secret(text: Option<&str>, findings: &[crate::privacy::SecretFinding]) -> bool {
    let Some(text) = text else {
        return false;
    };
    if findings.is_empty() {
        return false;
    }
    let covered = covered_utf16(text, findings);
    let total = text.encode_utf16().count().max(1);
    covered * 10 >= total * 6
}

fn is_email(text: &str) -> bool {
    whole(r"(?i)[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}", text)
}

fn is_url(text: &str) -> bool {
    if whole(r"(?i)https?://\S+", text) {
        return true;
    }
    whole(r"(?i)www\.\S+\.\S+", text)
}

fn contains_url(text: &str) -> bool {
    contains(r"(?i)https?://\S+", text)
}

fn is_phone(text: &str) -> bool {
    if is_date(text) {
        return false;
    }
    if !whole(r"\+?[0-9][0-9()\-\s.]{6,}[0-9]", text) {
        return false;
    }
    let digits = text.chars().filter(|ch| ch.is_ascii_digit()).count();
    if !(7..=15).contains(&digits) {
        return false;
    }
    let has_formatting = text.contains(['+', '(', ')', '-', ' ', '.']);
    if has_formatting {
        digits >= 7
    } else {
        digits >= 10
    }
}

fn is_json(text: &str) -> bool {
    let trimmed = text.trim();
    if !(trimmed.starts_with('{') || trimmed.starts_with('[')) {
        return false;
    }
    serde_json::from_str::<serde_json::Value>(trimmed).is_ok()
}

fn is_file_path(text: &str) -> bool {
    if is_url(text) {
        return false;
    }
    if whole(r"(?:/[^\s]+|~/[^\s]*)", text) {
        return true;
    }
    whole(r"[A-Za-z]:\\[^\s]+", text)
}

fn is_date(text: &str) -> bool {
    if whole(
        r"\d{4}-\d{2}-\d{2}(?:[T ]\d{2}:\d{2}(?::\d{2})?(?:Z|[+-]\d{2}:?\d{2})?)?",
        text,
    ) {
        return true;
    }
    whole(
        r"(?i)(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]* \d{1,2}, \d{4}",
        text,
    )
}

fn is_number(text: &str) -> bool {
    whole(r"[-+]?(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?", text)
}

fn parse_color(text: &str) -> Option<String> {
    parse_hex(text)
        .or_else(|| parse_rgb(text))
        .or_else(|| parse_hsl(text))
}

fn parse_hex(text: &str) -> Option<String> {
    if !whole(r"#[0-9A-Fa-f]{8}|#[0-9A-Fa-f]{6}|#[0-9A-Fa-f]{3}", text) {
        return None;
    }
    let mut digits = text[1..].to_string();
    if digits.len() == 3 {
        digits = digits.chars().flat_map(|ch| [ch, ch]).collect();
    }
    Some(format!("#{}", digits.to_uppercase()))
}

fn parse_rgb(text: &str) -> Option<String> {
    let pattern =
        r"(?i)rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})\s*(?:,\s*(\d*\.?\d+)\s*)?\)";
    if !whole(pattern, text) {
        return None;
    }
    let captures = first_match(&format!(r"\A{pattern}\z"), text)?;
    let r: i64 = captures.get(1)?.as_str().parse().ok()?;
    let g: i64 = captures.get(2)?.as_str().parse().ok()?;
    let b: i64 = captures.get(3)?.as_str().parse().ok()?;
    if !(0..=255).contains(&r) || !(0..=255).contains(&g) || !(0..=255).contains(&b) {
        return None;
    }
    let mut hex = format!("#{r:02X}{g:02X}{b:02X}");
    if let Some(alpha_raw) = captures.get(4) {
        if let Ok(alpha) = alpha_raw.as_str().parse::<f64>() {
            let scaled = if alpha <= 1.0 {
                (alpha * 255.0).round() as i64
            } else {
                alpha.round() as i64
            };
            if (0..255).contains(&scaled) {
                hex.push_str(&format!("{scaled:02X}"));
            }
        }
    }
    Some(hex)
}

fn parse_hsl(text: &str) -> Option<String> {
    let pattern = r"(?i)hsla?\(\s*(\d{1,3}(?:\.\d+)?)\s*,\s*(\d{1,3}(?:\.\d+)?)%\s*,\s*(\d{1,3}(?:\.\d+)?)%\s*(?:,\s*(\d*\.?\d+)\s*)?\)";
    if !whole(pattern, text) {
        return None;
    }
    let captures = first_match(&format!(r"\A{pattern}\z"), text)?;
    let h: f64 = captures.get(1)?.as_str().parse().ok()?;
    let s: f64 = captures.get(2)?.as_str().parse().ok()?;
    let l: f64 = captures.get(3)?.as_str().parse().ok()?;
    let (r, g, b) = hsl_to_rgb(h, s, l);
    Some(format!("#{r:02X}{g:02X}{b:02X}"))
}

fn hsl_to_rgb(h: f64, s: f64, l: f64) -> (i64, i64, i64) {
    let saturation = s.clamp(0.0, 100.0) / 100.0;
    let lightness = l.clamp(0.0, 100.0) / 100.0;
    let chroma = (1.0 - (2.0 * lightness - 1.0).abs()) * saturation;
    let hue = h.rem_euclid(360.0) / 60.0;
    let x = chroma * (1.0 - ((hue % 2.0) - 1.0).abs());
    let m = lightness - chroma / 2.0;
    let prime = if (0.0..1.0).contains(&hue) {
        (chroma, x, 0.0)
    } else if (1.0..2.0).contains(&hue) {
        (x, chroma, 0.0)
    } else if (2.0..3.0).contains(&hue) {
        (0.0, chroma, x)
    } else if (3.0..4.0).contains(&hue) {
        (0.0, x, chroma)
    } else if (4.0..5.0).contains(&hue) {
        (x, 0.0, chroma)
    } else {
        (chroma, 0.0, x)
    };
    let byte = |channel: f64| ((channel + m).clamp(0.0, 1.0) * 255.0).round() as i64;
    (byte(prime.0), byte(prime.1), byte(prime.2))
}

fn fence_language(text: &str) -> Option<String> {
    let captures = first_match(r"\A```([A-Za-z0-9_+-]*)\s*\n[\s\S]*```\s*\z", text)?;
    Some(
        captures
            .get(1)
            .map(|m| m.as_str().to_lowercase())
            .unwrap_or_default(),
    )
}

fn detect_language(text: &str) -> Option<String> {
    let rules: [(&str, &str, i32); 25] = [
        ("php", r"(?m)<\?php\b", 5),
        ("shell", r"(?m)^#!/.+\b(?:bash|sh|zsh)\b", 5),
        ("c", r#"(?m)^\s*#include\s*[<"]"#, 5),
        ("rust", r"(?m)\bfn\s+\w+\s*\(|\blet\s+mut\s+\w+", 4),
        ("go", r"(?m)^package\s+\w+\s*$", 5),
        ("go", r"(?m):=", 2),
        ("swift", r"(?m)\bguard\s+let\b", 5),
        (
            "swift",
            r"(?m)\bimport\s+(?:SwiftUI|Foundation|AppKit|Swift)\b",
            5,
        ),
        ("swift", r"(?m)\b(?:struct|enum|protocol|class)\s+\w+", 3),
        ("swift", r"(?m)\blet\s+\w+\s*:", 3),
        ("swift", r"(?m)\bfunc\s+\w+", 2),
        ("python", r"(?m)^(?:async\s+)?def\s+\w+.*:\s*$", 4),
        ("python", r"(?m)^from\s+\w+\s+import\s+\w+", 4),
        ("python", r"(?m)^import\s+\w+\s*$", 2),
        ("typescript", r"(?m)\binterface\s+\w+\s*\{", 4),
        ("typescript", r"(?m)\btype\s+\w+\s*=", 3),
        ("typescript", r"(?m):\s*(?:string|number|boolean)\b", 2),
        ("javascript", r"(?m)\bconsole\.log\s*\(", 3),
        ("javascript", r"(?m)\bfunction\s+\w+\s*\(", 3),
        ("javascript", r"(?m)=>", 2),
        ("javascript", r"(?m)\bconst\s+\w+\s*=", 1),
        ("kotlin", r"(?m)\bfun\s+\w+\s*\(", 4),
        ("java", r"(?m)\bpublic\s+class\s+\w+", 4),
        ("java", r"(?m)\bSystem\.out\.println\s*\(", 4),
        ("sql", r"(?is)\bselect\b[\s\S]+\bfrom\b", 4),
    ];
    let mut scores: BTreeMap<&str, i32> = BTreeMap::new();
    let mut first_index: BTreeMap<&str, usize> = BTreeMap::new();
    for (index, (language, pattern, weight)) in rules.iter().enumerate() {
        if contains(pattern, text) {
            *scores.entry(language).or_insert(0) += weight;
            first_index.entry(language).or_insert(index);
        }
    }
    let best = scores
        .iter()
        .filter(|(_, score)| **score >= 3)
        .max_by(|left, right| {
            left.1.cmp(right.1).then_with(|| {
                first_index
                    .get(right.0)
                    .unwrap_or(&0)
                    .cmp(first_index.get(left.0).unwrap_or(&0))
            })
        })
        .map(|(language, _)| (*language).to_string());
    best
}

fn looks_like_code(text: &str) -> bool {
    let has_braces = text.contains('{') && text.contains('}');
    let has_semicolon = text.contains(';');
    if has_braces && has_semicolon {
        return true;
    }
    text.contains('\n') && has_braces && text.contains("    ")
}

fn is_markdown(text: &str, language: Option<&str>) -> bool {
    if fence_language(text).is_some()
        && !text.contains("\n#")
        && !contains(r"\[[^\]]+\]\([^)]+\)", text)
    {
        let fence_count = all_fence_count(text);
        if fence_count <= 2 && !contains(r"(?m)^#{1,6}\s+\S", text) {
            return false;
        }
    }
    if contains(r"\[[^\]]+\]\([^)]+\)", text) {
        return true;
    }
    if contains(r"\*\*[^*\n]+\*\*", text) || contains(r"__[^_\n]+__", text) {
        return true;
    }
    let hash_languages = ["python", "shell", "ruby"];
    if language.is_none_or(|value| !hash_languages.contains(&value))
        && contains(r"(?m)^#{1,6} \S", text)
    {
        return true;
    }
    let lists = crate::text::all_matches(r"(?m)^[ ]{0,3}(?:[-*+]|\d+\.)\s+\S", text).len();
    lists >= 2 && language.is_none()
}

fn all_fence_count(text: &str) -> usize {
    crate::text::all_matches("```", text).len()
}
