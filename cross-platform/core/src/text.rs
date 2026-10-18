use regex::{Regex, RegexBuilder};

pub fn compile(pattern: &str) -> Regex {
    RegexBuilder::new(pattern)
        .build()
        .unwrap_or_else(|error| panic!("Invalid regular expression {pattern}: {error}"))
}

pub fn contains(pattern: &str, text: &str) -> bool {
    compile(pattern).is_match(text)
}

/// True when some match of `pattern` covers the entire string.
pub fn whole(pattern: &str, text: &str) -> bool {
    compile(pattern)
        .find_iter(text)
        .any(|hit| hit.start() == 0 && hit.end() == text.len())
}

pub fn replace(pattern: &str, text: &str, with: &str) -> String {
    compile(pattern).replace_all(text, with).into_owned()
}

pub fn first_match<'a>(pattern: &str, text: &'a str) -> Option<regex::Captures<'a>> {
    compile(pattern).captures(text)
}

pub fn all_matches(pattern: &str, text: &str) -> Vec<(usize, usize, Vec<Option<(usize, usize)>>)> {
    let expression = compile(pattern);
    let mut found = Vec::new();
    for captures in expression.captures_iter(text) {
        let full = captures
            .get(0)
            .map(|m| (m.start(), m.end()))
            .unwrap_or((0, 0));
        let mut groups = Vec::new();
        for index in 0..captures.len() {
            groups.push(captures.get(index).map(|m| (m.start(), m.end())));
        }
        found.push((full.0, full.1, groups));
    }
    found
}

pub fn fold_diacritics(text: &str) -> String {
    use unicode_normalization::UnicodeNormalization;
    text.nfd()
        .filter(|ch| !unicode_normalization::char::is_combining_mark(*ch))
        .collect::<String>()
        .to_lowercase()
}

pub fn contains_folded(haystack: &str, needle: &str) -> bool {
    let needle = needle.trim();
    if needle.is_empty() {
        return true;
    }
    fold_diacritics(haystack).contains(&fold_diacritics(needle))
}
