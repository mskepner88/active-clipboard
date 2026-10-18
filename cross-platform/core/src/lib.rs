//! Portable Active Clipboard behavior for Linux and Windows.
//!
//! The Swift package under `Sources/ActiveClipboardCore` is the original
//! implementation. This crate is the companion. Both run the JSON fixtures in
//! `/fixtures` so classification, privacy, transforms, snippets, packs, and the
//! coffee nudge stay the same.

#![forbid(unsafe_code)]

pub mod ai;
pub mod brand;
pub mod classify;
pub mod hashutil;
pub mod history;
pub mod hotkey;
pub mod jsonfmt;
pub mod model;
pub mod pack;
pub mod privacy;
pub mod snippet;
pub mod store;
pub mod text;
pub mod transform;

pub use ai::{authorize, may_contact_network, Authorization};
pub use brand::Brand;
pub use classify::classify;
pub use hashutil::{clip_hash, sha256_hex};
pub use history::{filter_history, prune, sort_clips};
pub use hotkey::{conflicts, HotkeyConflict};
pub use model::*;
pub use pack::{render_pack, PackBuilder, PackRenderOptions};
pub use privacy::{detect_secrets, expires_at, is_denied_app, mask, verdict, PrivacyVerdict};
pub use snippet::{
    promote, render_snippet, SnippetContext, SnippetEngine, SnippetFilenames, SnippetMarkdown,
    SnippetPromotion,
};
pub use store::{AppStore, IngestResult};
pub use transform::{apply_transform, offered_transforms, TransformContext};
