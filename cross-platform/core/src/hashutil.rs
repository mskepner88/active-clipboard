use sha2::{Digest, Sha256};
use unicode_normalization::UnicodeNormalization;

pub fn sha256_hex(bytes: &[u8]) -> String {
    let digest = Sha256::digest(bytes);
    digest.iter().map(|byte| format!("{byte:02x}")).collect()
}

/// Stable identity for dedupe. Text is Unicode-normalized and newline-normalized.
pub fn clip_hash(text: Option<&str>, image_data: Option<&[u8]>, file_paths: &[String]) -> String {
    let mut parts = Vec::new();
    if let Some(text) = text {
        let nfc: String = text.nfc().collect();
        let normalized = nfc.replace("\r\n", "\n").replace('\r', "\n");
        let trimmed = normalized.trim();
        if !trimmed.is_empty() {
            parts.push(format!("t:{trimmed}"));
        }
    }
    if let Some(image) = image_data {
        if !image.is_empty() {
            parts.push(format!("i:{}", sha256_hex(image)));
        }
    }
    let mut files: Vec<String> = file_paths
        .iter()
        .map(|path| path.trim().to_string())
        .filter(|path| !path.is_empty())
        .collect();
    files.sort();
    if !files.is_empty() {
        parts.push(format!("f:{}", files.join("\n")));
    }
    if parts.is_empty() {
        parts.push("empty".to_string());
    }
    sha256_hex(parts.join("\u{1e}").as_bytes())
}
