import Foundation

public enum TransformID: String, Codable, CaseIterable, Equatable, Hashable, Identifiable {
    case plainText
    case trimWhitespace
    case uppercase
    case lowercase
    case titleCase
    case stripURLTracking
    case prettyJSON
    case minifyJSON
    case markdownCodeFence
    case markdownBlockquote
    case listToComma
    case commaToList

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .plainText: return "Plain text"
        case .trimWhitespace: return "Trim and collapse whitespace"
        case .uppercase: return "UPPERCASE"
        case .lowercase: return "lowercase"
        case .titleCase: return "Title Case"
        case .stripURLTracking: return "Strip URL tracking"
        case .prettyJSON: return "Pretty-print JSON"
        case .minifyJSON: return "Minify JSON"
        case .markdownCodeFence: return "Wrap in code fence"
        case .markdownBlockquote: return "Quote as blockquote"
        case .listToComma: return "List to comma line"
        case .commaToList: return "Comma line to list"
        }
    }
}

public struct TransformContext: Equatable {
    public var plainText: String
    public var html: String?
    public var language: String?

    public init(plainText: String, html: String? = nil, language: String? = nil) {
        self.plainText = plainText
        self.html = html
        self.language = language
    }
}

public enum Transforms {
    public static let trackingParameterNames: Set<String> = [
        "utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content", "utm_id", "utm_name",
        "fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid",
        "mc_cid", "mc_eid", "igshid", "igsh", "_ga", "yclid", "twclid", "msclkid",
        "oly_anon_id", "oly_enc_id", "_hsenc", "_hsmi", "mkt_tok", "vero_id",
        "nr_email_referer", "si",
    ]

    public static func apply(_ id: TransformID, to context: TransformContext) -> String {
        switch id {
        case .plainText:
            return plainText(context)
        case .trimWhitespace:
            return collapseWhitespace(context.plainText)
        case .uppercase:
            return context.plainText.uppercased()
        case .lowercase:
            return context.plainText.lowercased()
        case .titleCase:
            return context.plainText.localizedCapitalized
        case .stripURLTracking:
            return stripTracking(in: context.plainText)
        case .prettyJSON:
            return reformatJSON(context.plainText, pretty: true)
        case .minifyJSON:
            return reformatJSON(context.plainText, pretty: false)
        case .markdownCodeFence:
            return codeFence(context.plainText, language: context.language)
        case .markdownBlockquote:
            return blockquote(context.plainText)
        case .listToComma:
            return listToComma(context.plainText)
        case .commaToList:
            return commaToList(context.plainText)
        }
    }

    /// Transforms offered for a clip that has text. JSON and URL actions stay available when the clip looks like that type.
    public static func offered(for classification: Classification, text: String) -> [TransformID] {
        var ids: [TransformID] = [
            .plainText,
            .trimWhitespace,
            .uppercase,
            .lowercase,
            .titleCase,
            .markdownCodeFence,
            .markdownBlockquote,
            .listToComma,
            .commaToList,
        ]
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if classification.tags.contains(.url) || classification.primary == .url
            || text.localizedCaseInsensitiveContains("http://")
            || text.localizedCaseInsensitiveContains("https://") {
            ids.insert(.stripURLTracking, at: 5)
        }
        if classification.tags.contains(.json) || classification.primary == .json
            || trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            ids.append(.prettyJSON)
            ids.append(.minifyJSON)
        }
        return ids
    }

    private static func plainText(_ context: TransformContext) -> String {
        if let html = context.html?.trimmingCharacters(in: .whitespacesAndNewlines), !html.isEmpty {
            return stripHTML(html)
        }
        if looksLikeHTML(context.plainText) {
            return stripHTML(context.plainText)
        }
        return context.plainText
    }

    static func stripHTML(_ html: String) -> String {
        var text = html
        text = TextMatching.replace(#"(?is)<script\b[^>]*>[\s\S]*?</script>"#, in: text, with: "")
        text = TextMatching.replace(#"(?is)<style\b[^>]*>[\s\S]*?</style>"#, in: text, with: "")
        text = TextMatching.replace(#"(?i)<br\s*/?>"#, in: text, with: "\n")
        text = TextMatching.replace(#"(?i)</p\s*>"#, in: text, with: "\n")
        text = TextMatching.replace(#"(?i)</div\s*>"#, in: text, with: "\n")
        text = TextMatching.replace(#"(?i)</tr\s*>"#, in: text, with: "\n")
        text = TextMatching.replace(#"(?i)</h[1-6]\s*>"#, in: text, with: "\n")
        text = TextMatching.replace(#"<[^>]+>"#, in: text, with: "")
        text = decodeEntities(text)
        return collapseWhitespace(text)
    }

    private static func looksLikeHTML(_ text: String) -> Bool {
        TextMatching.contains(#"(?i)</?[a-z][^>]*>"#, in: text)
    }

    private static func decodeEntities(_ text: String) -> String {
        applyNumericEntities(applyNamed(text))
    }

    private static func applyNamed(_ text: String) -> String {
        var result = text
        let named = [
            "&amp;": "&",
            "&lt;": "<",
            "&gt;": ">",
            "&quot;": "\"",
            "&apos;": "'",
            "&#39;": "'",
            "&nbsp;": " ",
        ]
        for (entity, value) in named {
            result = result.replacingOccurrences(of: entity, with: value, options: [.caseInsensitive])
        }
        return result
    }

    private static func applyNumericEntities(_ text: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: #"&#(\d+);"#, options: []) else {
            return text
        }
        let matches = expression.matches(in: text, options: [], range: TextMatching.fullRange(of: text)).reversed()
        var result = text
        for match in matches {
            guard let raw = TextMatching.group(1, in: match, text: result),
                  let scalar = UInt32(raw),
                  let unicode = UnicodeScalar(scalar),
                  let range = Range(match.range, in: result)
            else { continue }
            result.replaceSubrange(range, with: String(unicode))
        }
        return result
    }

    static func collapseWhitespace(_ text: String) -> String {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n").map { line -> String in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return TextMatching.replace(#"[ \t]{2,}"#, in: trimmed, with: " ")
        }
        var collapsed: [String] = []
        var blankRun = 0
        for line in lines {
            if line.isEmpty {
                blankRun += 1
                if blankRun <= 1 {
                    collapsed.append("")
                }
            } else {
                blankRun = 0
                collapsed.append(line)
            }
        }
        return collapsed.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func stripTracking(in text: String) -> String {
        let pattern = #"https?://[^\s<>]+"#
        guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return text
        }
        let matches = expression.matches(in: text, options: [], range: TextMatching.fullRange(of: text)).reversed()
        var result = text
        for match in matches {
            guard let range = Range(match.range, in: result) else { continue }
            var urlText = String(result[range])
            var trailing = ""
            while let last = urlText.last, [")", ".", ",", "]", "\""].contains(last) {
                trailing = String(last) + trailing
                urlText.removeLast()
            }
            let cleaned = stripTracking(fromURL: urlText) + trailing
            result.replaceSubrange(range, with: cleaned)
        }
        return result
    }

    static func stripTracking(fromURL urlString: String) -> String {
        guard var components = URLComponents(string: urlString), let items = components.queryItems else {
            return urlString
        }
        let kept = items.filter { item in
            !trackingParameterNames.contains(item.name.lowercased())
        }
        components.queryItems = kept.isEmpty ? nil : kept
        return components.string ?? urlString
    }

    private static func reformatJSON(_ text: String, pretty: Bool) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data)
        else { return text }
        var options: JSONSerialization.WritingOptions = [.sortedKeys]
        if pretty {
            options.insert(.prettyPrinted)
        }
        guard let output = try? JSONSerialization.data(withJSONObject: object, options: options),
              let string = String(data: output, encoding: .utf8)
        else { return text }
        return string
    }

    private static func codeFence(_ text: String, language: String?) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") && trimmed.hasSuffix("```") {
            return trimmed.hasSuffix("\n") ? trimmed : trimmed + "\n"
        }
        let info = language?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return "```\(info)\n\(trimmed)\n```\n"
    }

    private static func blockquote(_ text: String) -> String {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        return lines.map { line in
            line.isEmpty ? ">" : "> \(line)"
        }.joined(separator: "\n")
    }

    static func listToComma(_ text: String) -> String {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var items: [String] = []
        var sawMarker = false
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if let item = listItem(trimmed) {
                sawMarker = true
                items.append(item)
            } else {
                items.append(trimmed)
            }
        }
        guard sawMarker, !items.isEmpty else { return text }
        return items.joined(separator: ", ")
    }

    private static func listItem(_ line: String) -> String? {
        if let match = TextMatching.firstMatch(#"\A(?:[-*+]|\d+[.)])\s+(\S[\s\S]*)\z"#, in: line) {
            return TextMatching.group(1, in: match, text: line)
        }
        return nil
    }

    static func commaToList(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains(","), !trimmed.contains("\n") else { return text }
        let parts = trimmed.split(separator: ",", omittingEmptySubsequences: true).map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
        guard parts.count >= 2 else { return text }
        return parts.map { "- \($0)" }.joined(separator: "\n")
    }
}
