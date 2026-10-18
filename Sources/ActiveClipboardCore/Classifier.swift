import Foundation

public enum Classifier {
    public static func classify(_ input: ClipInput) -> Classification {
        let text = meaningfulText(from: input)
        var tags = Set<ClipKind>()
        var language: String?
        var colorHex: String?

        if input.hasImage {
            tags.insert(.image)
        }
        if !input.filePaths.isEmpty {
            tags.insert(.file)
        }

        if let text {
            if let hex = parseColor(text) {
                tags.insert(.color)
                colorHex = hex
            }
            if isEmail(text) {
                tags.insert(.email)
            }
            if isURL(text) || (input.urlString?.isEmpty == false && text == input.urlString) {
                tags.insert(.url)
            } else if containsURL(text) {
                tags.insert(.url)
            }
            if isPhone(text) {
                tags.insert(.phone)
            }
            if isJSON(text) {
                tags.insert(.json)
                tags.insert(.code)
                language = language ?? "json"
            }
            if isFilePath(text) {
                tags.insert(.filePath)
            }
            if isDate(text) {
                tags.insert(.date)
            }
            if isNumber(text) {
                tags.insert(.number)
            }

            if let fenced = fenceLanguage(text) {
                tags.insert(.code)
                if language == nil, !fenced.isEmpty {
                    language = fenced
                }
            }
            let detected = detectLanguage(text)
            if let detected {
                tags.insert(.code)
                if language == nil || language == "json" {
                    if language != "json" {
                        language = detected
                    }
                }
                if language == nil {
                    language = detected
                }
            } else if looksLikeCode(text) {
                tags.insert(.code)
            }

            if isMarkdown(text, language: language ?? detected) {
                tags.insert(.markdown)
            }
        }

        let findings = PrivacyFilter.detectSecrets(in: text ?? "")
        let sensitive = !findings.isEmpty
        let dominantSecret = isDominantSecret(text: text, findings: findings)
        if sensitive {
            tags.insert(.sensitive)
        }

        let structural = tags.subtracting([.sensitive])
        if structural.isEmpty && !dominantSecret {
            tags.insert(.plainText)
        }

        // A path that is only a copied file reference should read as a file, not a sentence.
        if input.filePaths.count == 1, let text, input.filePaths.contains(text) {
            tags.insert(.file)
        }

        let primary = choosePrimary(tags: tags, dominantSecret: dominantSecret, text: text, input: input)
        if primary == .plainText {
            tags.insert(.plainText)
        }

        let ordered = ClipKind.allCases.filter { tags.contains($0) }
        return Classification(
            primary: primary,
            tags: ordered,
            language: tags.contains(.code) ? language : nil,
            colorHex: colorHex,
            isSensitive: sensitive,
            secretKind: findings.first?.kind
        )
    }

    private static func meaningfulText(from input: ClipInput) -> String? {
        if let plain = input.plainText?.trimmingCharacters(in: .whitespacesAndNewlines), !plain.isEmpty {
            return plain
        }
        if let url = input.urlString?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty {
            return url
        }
        return nil
    }

    private static func choosePrimary(
        tags: Set<ClipKind>,
        dominantSecret: Bool,
        text: String?,
        input: ClipInput
    ) -> ClipKind {
        if dominantSecret {
            return .sensitive
        }
        if text == nil {
            if input.hasImage {
                return .image
            }
            if !input.filePaths.isEmpty {
                return .file
            }
        }
        let wholeURL = text.map(isURL) ?? false
        // A URL mentioned inside a document is a tag, not the primary kind, unless the clip is only that URL.
        let priority: [ClipKind] = [
            .email, .phone, .color, .date, .number, .json, .markdown, .code, .filePath, .url, .file, .image, .plainText,
        ]
        for kind in priority where tags.contains(kind) {
            if kind == .url && !wholeURL {
                continue
            }
            return kind
        }
        return .plainText
    }

    private static func isDominantSecret(text: String?, findings: [SecretFinding]) -> Bool {
        guard let text, !findings.isEmpty else { return false }
        let covered = findings.reduce(0) { $0 + $1.range.length }
        let total = max(text.utf16.count, 1)
        return covered * 10 >= total * 6
    }

    static func isEmail(_ text: String) -> Bool {
        TextMatching.whole(
            #"[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}"#,
            in: text,
            options: [.caseInsensitive]
        )
    }

    static func isURL(_ text: String) -> Bool {
        if TextMatching.whole(#"https?://\S+"#, in: text, options: [.caseInsensitive]) {
            return true
        }
        return TextMatching.whole(#"www\.\S+\.\S+"#, in: text, options: [.caseInsensitive])
    }

    static func containsURL(_ text: String) -> Bool {
        TextMatching.contains(#"https?://\S+"#, in: text, options: [.caseInsensitive])
    }

    static func isPhone(_ text: String) -> Bool {
        if isDate(text) {
            return false
        }
        guard TextMatching.whole(#"\+?[0-9][0-9()\-\s.]{6,}[0-9]"#, in: text) else {
            return false
        }
        let digits = text.filter(\.isNumber).count
        guard (7...15).contains(digits) else { return false }
        let hasFormatting = text.contains("+") || text.contains("(") || text.contains(")") || text.contains("-") || text.contains(" ") || text.contains(".")
        if hasFormatting {
            return digits >= 7
        }
        return digits >= 10
    }

    static func isJSON(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{") || trimmed.hasPrefix("[") else { return false }
        guard let data = trimmed.data(using: .utf8) else { return false }
        return (try? JSONSerialization.jsonObject(with: data)) != nil
    }

    static func isFilePath(_ text: String) -> Bool {
        if isURL(text) {
            return false
        }
        if TextMatching.whole(#"(?:/[^\s]+|~/[^\s]*)"#, in: text) {
            return true
        }
        return TextMatching.whole(#"[A-Za-z]:\\[^\s]+"#, in: text)
    }

    static func isDate(_ text: String) -> Bool {
        if TextMatching.whole(#"\d{4}-\d{2}-\d{2}(?:[T ]\d{2}:\d{2}(?::\d{2})?(?:Z|[+-]\d{2}:?\d{2})?)?"#, in: text) {
            return true
        }
        return TextMatching.whole(
            #"(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]* \d{1,2}, \d{4}"#,
            in: text,
            options: [.caseInsensitive]
        )
    }

    static func isNumber(_ text: String) -> Bool {
        TextMatching.whole(#"[-+]?(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?"#, in: text)
    }

    static func parseColor(_ text: String) -> String? {
        if let hex = parseHex(text) {
            return hex
        }
        if let rgb = parseRGB(text) {
            return rgb
        }
        if let hsl = parseHSL(text) {
            return hsl
        }
        return nil
    }

    private static func parseHex(_ text: String) -> String? {
        guard TextMatching.whole("#[0-9A-Fa-f]{8}|#[0-9A-Fa-f]{6}|#[0-9A-Fa-f]{3}", in: text) else {
            return nil
        }
        var digits = String(text.dropFirst())
        if digits.count == 3 {
            digits = digits.reduce(into: "") { $0.append(contentsOf: [$1, $1]) }
        }
        return "#" + digits.uppercased()
    }

    private static func parseRGB(_ text: String) -> String? {
        let pattern = #"rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})\s*(?:,\s*(\d*\.?\d+)\s*)?\)"#
        guard TextMatching.whole(pattern, in: text, options: [.caseInsensitive]),
              let match = TextMatching.firstMatch("\\A\(pattern)\\z", in: text, options: [.caseInsensitive])
        else { return nil }
        guard
            let r = intGroup(1, match: match, text: text),
            let g = intGroup(2, match: match, text: text),
            let b = intGroup(3, match: match, text: text),
            (0...255).contains(r), (0...255).contains(g), (0...255).contains(b)
        else { return nil }
        var hex = String(format: "#%02X%02X%02X", r, g, b)
        if let alphaRaw = TextMatching.group(4, in: match, text: text), let alpha = Double(alphaRaw) {
            let scaled: Int
            if alpha <= 1 {
                scaled = Int((alpha * 255).rounded())
            } else {
                scaled = Int(alpha.rounded())
            }
            if (0..<255).contains(scaled) {
                hex += String(format: "%02X", scaled)
            }
        }
        return hex
    }

    private static func parseHSL(_ text: String) -> String? {
        let pattern = #"hsla?\(\s*(\d{1,3}(?:\.\d+)?)\s*,\s*(\d{1,3}(?:\.\d+)?)%\s*,\s*(\d{1,3}(?:\.\d+)?)%\s*(?:,\s*(\d*\.?\d+)\s*)?\)"#
        guard TextMatching.whole(pattern, in: text, options: [.caseInsensitive]),
              let match = TextMatching.firstMatch("\\A\(pattern)\\z", in: text, options: [.caseInsensitive])
        else { return nil }
        guard
            let h = doubleGroup(1, match: match, text: text),
            let s = doubleGroup(2, match: match, text: text),
            let l = doubleGroup(3, match: match, text: text)
        else { return nil }
        let rgb = hslToRGB(h: h, s: s, l: l)
        return String(format: "#%02X%02X%02X", rgb.0, rgb.1, rgb.2)
    }

    private static func intGroup(_ index: Int, match: NSTextCheckingResult, text: String) -> Int? {
        TextMatching.group(index, in: match, text: text).flatMap(Int.init)
    }

    private static func doubleGroup(_ index: Int, match: NSTextCheckingResult, text: String) -> Double? {
        TextMatching.group(index, in: match, text: text).flatMap(Double.init)
    }

    private static func hslToRGB(h: Double, s: Double, l: Double) -> (Int, Int, Int) {
        let saturation = min(max(s, 0), 100) / 100
        let lightness = min(max(l, 0), 100) / 100
        let chroma = (1 - abs(2 * lightness - 1)) * saturation
        let hue = h.truncatingRemainder(dividingBy: 360) / 60
        let x = chroma * (1 - abs(hue.truncatingRemainder(dividingBy: 2) - 1))
        let m = lightness - chroma / 2
        let prime: (Double, Double, Double)
        switch hue {
        case 0..<1: prime = (chroma, x, 0)
        case 1..<2: prime = (x, chroma, 0)
        case 2..<3: prime = (0, chroma, x)
        case 3..<4: prime = (0, x, chroma)
        case 4..<5: prime = (x, 0, chroma)
        default: prime = (chroma, 0, x)
        }
        func byte(_ channel: Double) -> Int {
            Int((min(max(channel + m, 0), 1) * 255).rounded())
        }
        return (byte(prime.0), byte(prime.1), byte(prime.2))
    }

    private static func fenceLanguage(_ text: String) -> String? {
        guard let match = TextMatching.firstMatch(#"\A```([A-Za-z0-9_+-]*)\s*\n[\s\S]*```\s*\z"#, in: text) else {
            return nil
        }
        return TextMatching.group(1, in: match, text: text)?.lowercased()
    }

    static func detectLanguage(_ text: String) -> String? {
        let rules: [(String, String, Int)] = [
            ("php", #"(?m)<\?php\b"#, 5),
            ("shell", #"(?m)^#!/.+\b(?:bash|sh|zsh)\b"#, 5),
            ("c", #"(?m)^\s*#include\s*[<"]"#, 5),
            ("rust", #"(?m)\bfn\s+\w+\s*\(|\blet\s+mut\s+\w+"#, 4),
            ("go", #"(?m)^package\s+\w+\s*$"#, 5),
            ("go", #"(?m):="#, 2),
            ("swift", #"(?m)\bguard\s+let\b"#, 5),
            ("swift", #"(?m)\bimport\s+(?:SwiftUI|Foundation|AppKit|Swift)\b"#, 5),
            ("swift", #"(?m)\b(?:struct|enum|protocol|class)\s+\w+"#, 3),
            ("swift", #"(?m)\blet\s+\w+\s*:"#, 3),
            ("swift", #"(?m)\bfunc\s+\w+"#, 2),
            ("python", #"(?m)^(?:async\s+)?def\s+\w+.*:\s*$"#, 4),
            ("python", #"(?m)^from\s+\w+\s+import\s+\w+"#, 4),
            ("python", #"(?m)^import\s+\w+\s*$"#, 2),
            ("typescript", #"(?m)\binterface\s+\w+\s*\{"#, 4),
            ("typescript", #"(?m)\btype\s+\w+\s*="#, 3),
            ("typescript", #"(?m):\s*(?:string|number|boolean)\b"#, 2),
            ("javascript", #"(?m)\bconsole\.log\s*\("#, 3),
            ("javascript", #"(?m)\bfunction\s+\w+\s*\("#, 3),
            ("javascript", #"(?m)=>"#, 2),
            ("javascript", #"(?m)\bconst\s+\w+\s*="#, 1),
            ("kotlin", #"(?m)\bfun\s+\w+\s*\("#, 4),
            ("java", #"(?m)\bpublic\s+class\s+\w+"#, 4),
            ("java", #"(?m)\bSystem\.out\.println\s*\("#, 4),
            ("sql", #"(?is)\bselect\b[\s\S]+\bfrom\b"#, 4),
        ]
        var scores: [String: Int] = [:]
        for (language, pattern, weight) in rules where TextMatching.contains(pattern, in: text) {
            scores[language, default: 0] += weight
        }
        guard let best = scores.max(by: { $0.value < $1.value }), best.value >= 3 else {
            return nil
        }
        return best.key
    }

    private static func looksLikeCode(_ text: String) -> Bool {
        let hasBraces = text.contains("{") && text.contains("}")
        let hasSemicolon = text.contains(";")
        if hasBraces && hasSemicolon {
            return true
        }
        if text.contains("\n") && hasBraces && text.contains("    ") {
            return true
        }
        return false
    }

    private static func isMarkdown(_ text: String, language: String?) -> Bool {
        if fenceLanguage(text) != nil && !text.contains("\n#") && !TextMatching.contains(#"\[[^\]]+\]\([^)]+\)"#, in: text) {
            // A single fenced snippet is code. Markdown tags are for documents that use markdown structure.
            let fenceCount = TextMatching.all(#"```"#, in: text).count
            if fenceCount <= 2 && !TextMatching.contains(#"(?m)^#{1,6}\s+\S"#, in: text) {
                return false
            }
        }
        if TextMatching.contains(#"\[[^\]]+\]\([^)]+\)"#, in: text) {
            return true
        }
        if TextMatching.contains(#"\*\*[^*\n]+\*\*"#, in: text) || TextMatching.contains(#"__[^_\n]+__"#, in: text) {
            return true
        }
        let hashLanguages: Set<String> = ["python", "shell", "ruby"]
        if language.map({ hashLanguages.contains($0) }) != true,
           TextMatching.contains(#"(?m)^#{1,6} \S"#, in: text) {
            return true
        }
        let lists = TextMatching.all(#"(?m)^[ ]{0,3}(?:[-*+]|\d+\.)\s+\S"#, in: text)
        if lists.count >= 2 && language == nil {
            return true
        }
        return false
    }
}
