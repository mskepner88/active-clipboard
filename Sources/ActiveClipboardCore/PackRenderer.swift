import Foundation

public struct PackRenderOptions: Equatable {
    public var timeZone: TimeZone
    public var includeEmptySections: Bool

    public init(timeZone: TimeZone = TimeZone(secondsFromGMT: 0) ?? .current, includeEmptySections: Bool = true) {
        self.timeZone = timeZone
        self.includeEmptySections = includeEmptySections
    }
}

public enum PackBuilder {
    public static func item(from clip: Clip, section: HandoffSection? = nil) -> PackItem {
        let preview = clip.menuTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = preview.isEmpty ? clip.classification.primary.label : String(preview.prefix(80))
        let body: String
        if clip.classification.isSensitive {
            body = "[sensitive clip omitted]"
        } else if let text = clip.plainText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            body = text
        } else if let url = clip.urlString, !url.isEmpty {
            body = url
        } else if !clip.filePaths.isEmpty {
            body = clip.filePaths.joined(separator: "\n")
        } else if clip.imageRelativePath != nil {
            body = "[image]"
        } else {
            body = ""
        }
        return PackItem(
            id: clip.id,
            title: title,
            body: body,
            sourceApp: clip.sourceAppName,
            capturedAt: clip.createdAt,
            section: section
        )
    }

    public static func make(
        title: String,
        template: PackTemplate,
        clips: [Clip],
        sections: [UUID: HandoffSection] = [:],
        notes: String = "",
        now: Date = Date()
    ) -> ContextPack {
        ContextPack(
            title: title,
            template: template,
            items: clips.map { item(from: $0, section: sections[$0.id]) },
            notes: notes,
            createdAt: now,
            updatedAt: now
        )
    }
}

public enum PackRenderer {
    public static func render(_ pack: ContextPack, options: PackRenderOptions = PackRenderOptions()) -> String {
        switch pack.template {
        case .plainBundle:
            return renderPlain(pack, options: options)
        case .handoffTaskRecord:
            return renderHandoff(pack, options: options)
        }
    }

    public static func formatTimestamp(_ date: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let stamp = formatter.string(from: date)
        let zone = timeZone.abbreviation(for: date) ?? "UTC"
        return "\(stamp) \(zone)"
    }

    private static func renderPlain(_ pack: ContextPack, options: PackRenderOptions) -> String {
        var lines: [String] = ["# \(pack.title)", ""]
        if !pack.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append(pack.notes.trimmingCharacters(in: .whitespacesAndNewlines))
            lines.append("")
        }
        for item in pack.items {
            lines.append("## \(item.title)")
            lines.append("")
            if let meta = metaLine(item, options: options) {
                lines.append(meta)
                lines.append("")
            }
            lines.append(item.body.trimmingCharacters(in: .whitespacesAndNewlines))
            lines.append("")
        }
        return finish(lines)
    }

    private static func renderHandoff(_ pack: ContextPack, options: PackRenderOptions) -> String {
        var lines: [String] = ["# \(pack.title)", ""]
        if !pack.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append(pack.notes.trimmingCharacters(in: .whitespacesAndNewlines))
            lines.append("")
        }
        let grouped = Dictionary(grouping: pack.items) { item in
            item.section ?? .sources
        }
        for section in HandoffSection.allCases {
            let items = grouped[section] ?? []
            if items.isEmpty && !options.includeEmptySections {
                continue
            }
            lines.append("## \(section.heading)")
            lines.append("")
            if items.isEmpty {
                lines.append("_None provided._")
                lines.append("")
                continue
            }
            let showItemHeading = section == .sources || items.count > 1
            for item in items {
                if showItemHeading {
                    lines.append("### \(item.title)")
                    lines.append("")
                }
                if let meta = metaLine(item, options: options) {
                    lines.append(meta)
                    lines.append("")
                }
                lines.append(item.body.trimmingCharacters(in: .whitespacesAndNewlines))
                lines.append("")
            }
        }
        return finish(lines)
    }

    private static func metaLine(_ item: PackItem, options: PackRenderOptions) -> String? {
        var bits: [String] = []
        if let source = item.sourceApp, !source.isEmpty {
            bits.append(source)
        }
        if let captured = item.capturedAt {
            bits.append(formatTimestamp(captured, timeZone: options.timeZone))
        }
        guard !bits.isEmpty else { return nil }
        return "_" + bits.joined(separator: " · ") + "_"
    }

    private static func finish(_ lines: [String]) -> String {
        var text = lines.joined(separator: "\n")
        while text.hasSuffix("\n\n") {
            text.removeLast()
        }
        if !text.hasSuffix("\n") {
            text.append("\n")
        }
        return text
    }
}
