import Foundation

public enum HistoryQuery {
    public static func sorted(_ clips: [Clip]) -> [Clip] {
        clips.sorted { lhs, rhs in
            if lhs.pinned != rhs.pinned {
                return lhs.pinned && !rhs.pinned
            }
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.id.uuidString > rhs.id.uuidString
        }
    }

    public static func filter(_ clips: [Clip], search: String, kind: ClipKind?) -> [Clip] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return sorted(clips).filter { clip in
            if let kind, clip.classification.primary != kind, !clip.classification.tags.contains(kind) {
                return false
            }
            if query.isEmpty {
                return true
            }
            return clip.searchBlob.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}

public enum Retention {
    /// Drops expired secrets, then unpinned clips past the age limit, then unpinned clips past the count limit.
    /// Pinned clips are kept except when they are expired secrets.
    public static func pruned(_ clips: [Clip], countLimit: Int, dayLimit: Int, now: Date) -> [Clip] {
        var kept = clips.filter { clip in
            guard let expires = clip.expiresAt else { return true }
            return expires > now
        }
        if dayLimit > 0 {
            let cutoff = now.addingTimeInterval(-Double(dayLimit) * 86_400)
            kept = kept.filter { clip in
                clip.pinned || clip.updatedAt >= cutoff
            }
        }
        if countLimit > 0 {
            let pinned = kept.filter(\.pinned)
            let unpinned = HistoryQuery.sorted(kept.filter { !$0.pinned })
            let limited = Array(unpinned.prefix(countLimit))
            kept = pinned + limited
        }
        return HistoryQuery.sorted(kept)
    }
}
