use chrono::{DateTime, Duration, Utc};

use crate::model::{Clip, ClipKind};
use crate::text::contains_folded;

pub fn sort_clips(clips: &[Clip]) -> Vec<Clip> {
    let mut sorted = clips.to_vec();
    sorted.sort_by(|left, right| {
        right
            .pinned
            .cmp(&left.pinned)
            .then(right.updated_at.cmp(&left.updated_at))
            .then(
                right
                    .id
                    .to_string()
                    .to_ascii_uppercase()
                    .cmp(&left.id.to_string().to_ascii_uppercase()),
            )
    });
    sorted
}

pub fn filter_history(clips: &[Clip], search: &str, kind: Option<ClipKind>) -> Vec<Clip> {
    let query = search.trim();
    sort_clips(clips)
        .into_iter()
        .filter(|clip| {
            if let Some(kind) = kind {
                if clip.classification.primary != kind && !clip.classification.tags.contains(&kind)
                {
                    return false;
                }
            }
            if query.is_empty() {
                return true;
            }
            contains_folded(&clip.search_blob(), query)
        })
        .collect()
}

/// Drops expired secrets, then unpinned clips past the age limit, then unpinned clips past the count limit.
/// Pinned clips are kept except when they are expired secrets.
pub fn prune(clips: &[Clip], count_limit: i64, day_limit: i64, now: DateTime<Utc>) -> Vec<Clip> {
    let mut kept: Vec<Clip> = clips
        .iter()
        .filter(|clip| match clip.expires_at {
            Some(expires) => expires > now,
            None => true,
        })
        .cloned()
        .collect();
    if day_limit > 0 {
        let cutoff = now - Duration::seconds(day_limit * 86_400);
        kept.retain(|clip| clip.pinned || clip.updated_at >= cutoff);
    }
    if count_limit > 0 {
        let pinned: Vec<Clip> = kept.iter().filter(|clip| clip.pinned).cloned().collect();
        let unpinned = sort_clips(
            &kept
                .iter()
                .filter(|clip| !clip.pinned)
                .cloned()
                .collect::<Vec<_>>(),
        );
        let limited: Vec<Clip> = unpinned.into_iter().take(count_limit as usize).collect();
        kept = pinned.into_iter().chain(limited).collect();
    }
    sort_clips(&kept)
}
