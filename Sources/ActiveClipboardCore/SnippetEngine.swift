import Foundation

public struct SnippetVariable: Equatable, Hashable, Identifiable {
    public var name: String
    public var isBuiltIn: Bool

    public var id: String { name }

    public init(name: String, isBuiltIn: Bool) {
        self.name = name
        self.isBuiltIn = isBuiltIn
    }
}

public struct SnippetContext: Equatable {
    public var clipboard: String
    public var selection: String
    public var date: Date
    public var timeZone: TimeZone
    public var values: [String: String]

    public init(
        clipboard: String = "",
        selection: String = "",
        date: Date = Date(),
        timeZone: TimeZone = TimeZone(secondsFromGMT: 0) ?? .current,
        values: [String: String] = [:]
    ) {
        self.clipboard = clipboard
        self.selection = selection
        self.date = date
        self.timeZone = timeZone
        self.values = values
    }
}

public enum SnippetBuiltins {
    public static let names: Set<String> = ["clipboard", "date", "selection"]
}

public enum SnippetEngine {
    /// `{{name}}` with optional inner whitespace. A leading `{` does not start a variable.
    private static let pattern = #"(?<!\{)\{\{\s*([A-Za-z_][A-Za-z0-9_]*)\s*\}\}"#

    public static func variables(in template: String) -> [SnippetVariable] {
        var seen = Set<String>()
        var ordered: [SnippetVariable] = []
        for match in TextMatching.all(pattern, in: template) {
            guard let name = TextMatching.group(1, in: match, text: template), seen.insert(name).inserted else {
                continue
            }
            ordered.append(SnippetVariable(name: name, isBuiltIn: SnippetBuiltins.names.contains(name)))
        }
        return ordered
    }

    public static func userVariables(in template: String) -> [SnippetVariable] {
        variables(in: template).filter { !$0.isBuiltIn }
    }

    public static func render(_ template: String, context: SnippetContext) -> String {
        let matches = TextMatching.all(pattern, in: template).reversed()
        var result = template
        for match in matches {
            guard let name = TextMatching.group(1, in: match, text: result),
                  let range = Range(match.range, in: result)
            else { continue }
            result.replaceSubrange(range, with: value(for: name, context: context) ?? matchText(result, match))
        }
        return result
    }

    /// Value for a variable. Explicit `context.values` override builtins. Unknown names stay as `{{name}}` (returns nil here).
    public static func value(for name: String, context: SnippetContext) -> String? {
        if let provided = context.values[name] {
            return provided
        }
        switch name {
        case "clipboard":
            return context.clipboard
        case "selection":
            return context.selection
        case "date":
            return formatDate(context.date, timeZone: context.timeZone)
        default:
            return nil
        }
    }

    public static func formatDate(_ date: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static func matchText(_ text: String, _ match: NSTextCheckingResult) -> String {
        guard let range = Range(match.range, in: text) else { return "" }
        return String(text[range])
    }
}

public enum SnippetFilenames {
    public static func make(title: String, id: UUID) -> String {
        var slug = ""
        var pendingDash = false
        for scalar in title.lowercased().unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                if pendingDash, !slug.isEmpty {
                    slug.append("-")
                }
                pendingDash = false
                slug.unicodeScalars.append(scalar)
            } else {
                pendingDash = true
            }
        }
        let trimmed = slug.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        let base = trimmed.isEmpty ? "snippet" : String(trimmed.prefix(40))
        let short = id.uuidString.prefix(8).lowercased()
        return "\(base)-\(short).md"
    }
}

public enum SnippetFactory {
    public static func promote(_ clip: Clip, now: Date = Date()) -> SnippetPromotion {
        if clip.classification.isSensitive {
            return .refusedSensitive
        }
        let raw = clip.plainText ?? clip.urlString ?? clip.filePaths.joined(separator: "\n")
        let firstLine = raw.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        var title = firstLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.count > 60 {
            title = String(title.prefix(60)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if title.isEmpty {
            title = "Snippet"
        }
        let id = UUID()
        return .snippet(
            Snippet(
                id: id,
                title: title,
                body: raw,
                tags: clip.classification.tags.map(\.label),
                notes: "Promoted from the clipboard.",
                createdAt: now,
                updatedAt: now,
                filename: SnippetFilenames.make(title: title, id: id)
            )
        )
    }
}

public enum SnippetMarkdown {
    public static func serialize(_ snippet: Snippet) -> String {
        let lines = [
            "---",
            "id: \(snippet.id.uuidString)",
            "title: \(yamlScalar(snippet.title))",
            "tags: [\(snippet.tags.map(yamlScalar).joined(separator: ", "))]",
            "notes: \(yamlScalar(snippet.notes))",
            "created: \(isoString(snippet.createdAt))",
            "updated: \(isoString(snippet.updatedAt))",
            "---",
            "",
            snippet.body,
        ]
        var text = lines.joined(separator: "\n")
        if !text.hasSuffix("\n") {
            text.append("\n")
        }
        return text
    }

    public static func parse(_ text: String, filename: String, now: Date = Date()) -> Snippet {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let header: String?
        var body: String
        if normalized.hasPrefix("---\n"), let close = normalized.range(of: "\n---\n", range: normalized.index(normalized.startIndex, offsetBy: 4)..<normalized.endIndex) {
            header = String(normalized[normalized.index(normalized.startIndex, offsetBy: 4)..<close.lowerBound])
            body = String(normalized[close.upperBound...])
            if body.hasPrefix("\n") {
                body.removeFirst()
            }
        } else {
            header = nil
            body = normalized
        }
        if body.hasSuffix("\n") {
            body.removeLast()
        }

        var fields: [String: String] = [:]
        if let header {
            for line in header.split(separator: "\n", omittingEmptySubsequences: false) {
                let row = String(line)
                guard let colon = row.firstIndex(of: ":") else { continue }
                let key = row[..<colon].trimmingCharacters(in: .whitespaces)
                let value = row[row.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                if !key.isEmpty {
                    fields[key] = value
                }
            }
        }

        let id = fields["id"].flatMap(UUID.init(uuidString:)) ?? UUID()
        let title = fields["title"].flatMap(parseScalar) ?? defaultTitle(filename: filename)
        let notes = fields["notes"].flatMap(parseScalar) ?? ""
        let tags = fields["tags"].map(parseList) ?? []
        let created = fields["created"].flatMap(parseDate) ?? now
        let updated = fields["updated"].flatMap(parseDate) ?? created
        return Snippet(
            id: id,
            title: title,
            body: body,
            tags: tags,
            notes: notes,
            createdAt: created,
            updatedAt: updated,
            filename: filename
        )
    }

    private static func defaultTitle(filename: String) -> String {
        let base = (filename as NSString).deletingPathExtension
        return base.isEmpty ? "Snippet" : base
    }

    static func yamlScalar(_ value: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [value]),
              let encoded = String(data: data, encoding: .utf8)
        else {
            return "\"\""
        }
        // JSONSerialization wraps a one-element array as ["..."].
        guard encoded.hasPrefix("["), encoded.hasSuffix("]") else { return "\"\"" }
        return String(encoded.dropFirst().dropLast())
    }

    static func parseScalar(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("\"") {
            if let data = trimmed.data(using: .utf8),
               let value = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? String {
                return value
            }
        }
        return trimmed
    }

    static func parseList(_ raw: String) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else {
            return trimmed.isEmpty ? [] : [parseScalar(trimmed)]
        }
        let inner = trimmed.dropFirst().dropLast()
        if inner.trimmingCharacters(in: .whitespaces).isEmpty {
            return []
        }
        var items: [String] = []
        var current = ""
        var inQuotes = false
        var escaped = false
        for character in inner {
            if escaped {
                current.append(character)
                escaped = false
                continue
            }
            if character == "\\" && inQuotes {
                current.append(character)
                escaped = true
                continue
            }
            if character == "\"" {
                current.append(character)
                inQuotes.toggle()
                continue
            }
            if character == "," && !inQuotes {
                let piece = current.trimmingCharacters(in: .whitespaces)
                if !piece.isEmpty {
                    items.append(parseScalar(piece))
                }
                current = ""
                continue
            }
            current.append(character)
        }
        let piece = current.trimmingCharacters(in: .whitespaces)
        if !piece.isEmpty {
            items.append(parseScalar(piece))
        }
        return items
    }

    private static func parseDate(_ raw: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: raw) {
            return date
        }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: raw)
    }

    private static func isoString(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}
