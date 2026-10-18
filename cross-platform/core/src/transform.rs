use crate::jsonfmt::foundation_json;
use crate::model::{Classification, ClipKind, TransformId};
use crate::text::{contains, first_match, replace};

pub struct TransformContext<'a> {
    pub plain_text: &'a str,
    pub html: Option<&'a str>,
    pub language: Option<&'a str>,
}

pub fn apply_transform(id: TransformId, context: TransformContext<'_>) -> String {
    match id {
        TransformId::PlainText => plain_text(&context),
        TransformId::TrimWhitespace => collapse_whitespace(context.plain_text),
        TransformId::Uppercase => context.plain_text.to_uppercase(),
        TransformId::Lowercase => context.plain_text.to_lowercase(),
        TransformId::TitleCase => title_case(context.plain_text),
        TransformId::StripUrlTracking => strip_tracking(context.plain_text),
        TransformId::PrettyJson => reformat_json(context.plain_text, true),
        TransformId::MinifyJson => reformat_json(context.plain_text, false),
        TransformId::MarkdownCodeFence => code_fence(context.plain_text, context.language),
        TransformId::MarkdownBlockquote => blockquote(context.plain_text),
        TransformId::ListToComma => list_to_comma(context.plain_text),
        TransformId::CommaToList => comma_to_list(context.plain_text),
    }
}

pub fn offered_transforms(classification: &Classification, text: &str) -> Vec<TransformId> {
    let mut ids = vec![
        TransformId::PlainText,
        TransformId::TrimWhitespace,
        TransformId::Uppercase,
        TransformId::Lowercase,
        TransformId::TitleCase,
        TransformId::MarkdownCodeFence,
        TransformId::MarkdownBlockquote,
        TransformId::ListToComma,
        TransformId::CommaToList,
    ];
    let lowered = text.to_lowercase();
    if classification.tags.contains(&ClipKind::Url)
        || classification.primary == ClipKind::Url
        || lowered.contains("http://")
        || lowered.contains("https://")
    {
        ids.insert(5, TransformId::StripUrlTracking);
    }
    let trimmed = text.trim();
    if classification.tags.contains(&ClipKind::Json)
        || classification.primary == ClipKind::Json
        || trimmed.starts_with('{')
        || trimmed.starts_with('[')
    {
        ids.push(TransformId::PrettyJson);
        ids.push(TransformId::MinifyJson);
    }
    ids
}

const TRACKING: &[&str] = &[
    "utm_source",
    "utm_medium",
    "utm_campaign",
    "utm_term",
    "utm_content",
    "utm_id",
    "utm_name",
    "fbclid",
    "gclid",
    "gclsrc",
    "dclid",
    "gbraid",
    "wbraid",
    "mc_cid",
    "mc_eid",
    "igshid",
    "igsh",
    "_ga",
    "yclid",
    "twclid",
    "msclkid",
    "oly_anon_id",
    "oly_enc_id",
    "_hsenc",
    "_hsmi",
    "mkt_tok",
    "vero_id",
    "nr_email_referer",
    "si",
];

fn plain_text(context: &TransformContext<'_>) -> String {
    if let Some(html) = context.html.map(str::trim).filter(|html| !html.is_empty()) {
        return strip_html(html);
    }
    if looks_like_html(context.plain_text) {
        return strip_html(context.plain_text);
    }
    context.plain_text.to_string()
}

fn strip_html(html: &str) -> String {
    let mut text = html.to_string();
    text = replace(r"(?is)<script\b[^>]*>[\s\S]*?</script>", &text, "");
    text = replace(r"(?is)<style\b[^>]*>[\s\S]*?</style>", &text, "");
    text = replace(r"(?i)<br\s*/?>", &text, "\n");
    text = replace(r"(?i)</p\s*>", &text, "\n");
    text = replace(r"(?i)</div\s*>", &text, "\n");
    text = replace(r"(?i)</tr\s*>", &text, "\n");
    text = replace(r"(?i)</h[1-6]\s*>", &text, "\n");
    text = replace(r"<[^>]+>", &text, "");
    text = decode_entities(&text);
    collapse_whitespace(&text)
}

fn looks_like_html(text: &str) -> bool {
    contains(r"(?i)</?[a-z][^>]*>", text)
}

fn decode_entities(text: &str) -> String {
    apply_numeric_entities(&apply_named(text))
}

fn apply_named(text: &str) -> String {
    let named = [
        ("&amp;", "&"),
        ("&lt;", "<"),
        ("&gt;", ">"),
        ("&quot;", "\""),
        ("&apos;", "'"),
        ("&#39;", "'"),
        ("&nbsp;", " "),
    ];
    let mut result = text.to_string();
    for (entity, value) in named {
        result = replace_ascii_ignore_case(&result, entity, value);
    }
    result
}

fn replace_ascii_ignore_case(text: &str, entity: &str, value: &str) -> String {
    let bytes = text.as_bytes();
    let needle = entity.as_bytes();
    let mut out = String::new();
    let mut index = 0;
    while index < bytes.len() {
        if index + needle.len() <= bytes.len()
            && bytes[index..index + needle.len()].eq_ignore_ascii_case(needle)
        {
            out.push_str(value);
            index += needle.len();
            continue;
        }
        let ch = text[index..].chars().next().unwrap();
        out.push(ch);
        index += ch.len_utf8();
    }
    out
}

fn apply_numeric_entities(text: &str) -> String {
    let expression = crate::text::compile(r"&#(\d+);");
    let matches: Vec<(usize, usize, u32)> = expression
        .captures_iter(text)
        .filter_map(|captures| {
            let full = captures.get(0)?;
            let raw = captures.get(1)?.as_str().parse::<u32>().ok()?;
            Some((full.start(), full.end(), raw))
        })
        .collect();
    let mut result = text.to_string();
    for (start, end, scalar) in matches.into_iter().rev() {
        if let Some(unicode) = char::from_u32(scalar) {
            if result.is_char_boundary(start) && result.is_char_boundary(end) {
                result.replace_range(start..end, &unicode.to_string());
            }
        }
    }
    result
}

pub fn collapse_whitespace(text: &str) -> String {
    let normalized = text.replace("\r\n", "\n").replace('\r', "\n");
    let lines: Vec<String> = normalized
        .split('\n')
        .map(|line| {
            let trimmed = line.trim_matches(|ch: char| ch == ' ' || ch == '\t');
            replace(r"[ \t]{2,}", trimmed, " ")
        })
        .collect();
    let mut collapsed = Vec::new();
    let mut blank_run = 0;
    for line in lines {
        if line.is_empty() {
            blank_run += 1;
            if blank_run <= 1 {
                collapsed.push(String::new());
            }
        } else {
            blank_run = 0;
            collapsed.push(line);
        }
    }
    collapsed.join("\n").trim().to_string()
}

fn strip_tracking(text: &str) -> String {
    let expression = crate::text::compile(r"(?i)https?://[^\s<>]+");
    let spans: Vec<(usize, usize)> = expression
        .find_iter(text)
        .map(|hit| (hit.start(), hit.end()))
        .collect();
    let mut result = text.to_string();
    for (start, end) in spans.into_iter().rev() {
        let mut url_text = result[start..end].to_string();
        let mut trailing = String::new();
        while let Some(last) = url_text.chars().last() {
            if matches!(last, ')' | '.' | ',' | ']' | '"') {
                trailing.insert(0, last);
                url_text.pop();
            } else {
                break;
            }
        }
        let cleaned = format!("{}{}", strip_tracking_url(&url_text), trailing);
        result.replace_range(start..end, &cleaned);
    }
    result
}

fn strip_tracking_url(url_string: &str) -> String {
    let Some(query_at) = url_string.find('?') else {
        return url_string.to_string();
    };
    let (base, query) = url_string.split_at(query_at);
    let query = &query[1..];
    let (query, fragment) = match query.split_once('#') {
        Some((q, f)) => (q, Some(f)),
        None => (query, None),
    };
    if query.is_empty() && fragment.is_none() {
        return url_string.to_string();
    }
    let mut kept = Vec::new();
    for part in query.split('&') {
        if part.is_empty() {
            continue;
        }
        let name = part.split('=').next().unwrap_or(part);
        let decoded_name = name.replace('+', " ");
        if TRACKING
            .iter()
            .any(|item| item.eq_ignore_ascii_case(&decoded_name))
        {
            continue;
        }
        kept.push(part);
    }
    let mut out = base.to_string();
    if !kept.is_empty() {
        out.push('?');
        out.push_str(&kept.join("&"));
    }
    if let Some(fragment) = fragment {
        out.push('#');
        out.push_str(fragment);
    }
    out
}

fn reformat_json(text: &str, pretty: bool) -> String {
    foundation_json(text, pretty).unwrap_or_else(|| text.to_string())
}

fn code_fence(text: &str, language: Option<&str>) -> String {
    let trimmed = text.trim();
    if trimmed.starts_with("```") && trimmed.ends_with("```") {
        if trimmed.ends_with('\n') {
            return trimmed.to_string();
        }
        return format!("{trimmed}\n");
    }
    let info = language.unwrap_or("").trim();
    format!("```{info}\n{trimmed}\n```\n")
}

fn blockquote(text: &str) -> String {
    text.replace("\r\n", "\n")
        .split('\n')
        .map(|line| {
            if line.is_empty() {
                ">".to_string()
            } else {
                format!("> {line}")
            }
        })
        .collect::<Vec<_>>()
        .join("\n")
}

fn list_to_comma(text: &str) -> String {
    let owned = text.replace("\r\n", "\n");
    let lines: Vec<&str> = owned.split('\n').collect();
    let mut items = Vec::new();
    let mut saw_marker = false;
    for line in lines {
        let trimmed = line.trim_matches(|ch: char| ch == ' ' || ch == '\t');
        if trimmed.is_empty() {
            continue;
        }
        if let Some(item) = list_item(trimmed) {
            saw_marker = true;
            items.push(item);
        } else {
            items.push(trimmed.to_string());
        }
    }
    if !saw_marker || items.is_empty() {
        return text.to_string();
    }
    items.join(", ")
}

fn list_item(line: &str) -> Option<String> {
    let captures = first_match(r"\A(?:[-*+]|\d+[.)])\s+(\S[\s\S]*)\z", line)?;
    Some(captures.get(1)?.as_str().to_string())
}

fn comma_to_list(text: &str) -> String {
    let trimmed = text.trim();
    if !trimmed.contains(',') || trimmed.contains('\n') {
        return text.to_string();
    }
    let parts: Vec<&str> = trimmed
        .split(',')
        .map(str::trim)
        .filter(|part| !part.is_empty())
        .collect();
    if parts.len() < 2 {
        return text.to_string();
    }
    parts
        .iter()
        .map(|part| format!("- {part}"))
        .collect::<Vec<_>>()
        .join("\n")
}

fn title_case(text: &str) -> String {
    let mut out = String::new();
    let mut new_word = true;
    for ch in text.chars() {
        if ch.is_alphanumeric() {
            if new_word {
                out.extend(ch.to_uppercase());
                new_word = false;
            } else {
                out.extend(ch.to_lowercase());
            }
        } else {
            out.push(ch);
            new_word = true;
        }
    }
    out
}
