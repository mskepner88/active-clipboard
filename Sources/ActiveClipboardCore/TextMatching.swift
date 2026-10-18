import Foundation

enum TextMatching {
    static func regex(_ pattern: String, options: NSRegularExpression.Options = []) -> NSRegularExpression {
        do {
            return try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            preconditionFailure("Invalid regular expression \(pattern): \(error)")
        }
    }

    static func fullRange(of text: String) -> NSRange {
        NSRange(text.startIndex..., in: text)
    }

    static func firstMatch(
        _ pattern: String,
        in text: String,
        options: NSRegularExpression.Options = []
    ) -> NSTextCheckingResult? {
        let expression = regex(pattern, options: options)
        return expression.firstMatch(in: text, options: [], range: fullRange(of: text))
    }

    static func contains(
        _ pattern: String,
        in text: String,
        options: NSRegularExpression.Options = []
    ) -> Bool {
        firstMatch(pattern, in: text, options: options) != nil
    }

    /// True when some match of `pattern` covers the entire string.
    /// Patterns are not wrapped in a group, so internal `)` characters stay intact.
    /// Put the longest alternative first when the pattern uses `|`.
    static func whole(
        _ pattern: String,
        in text: String,
        options: NSRegularExpression.Options = []
    ) -> Bool {
        let span = fullRange(of: text)
        return all(pattern, in: text, options: options).contains { match in
            match.range.location == 0 && match.range.length == span.length
        }
    }

    static func replace(
        _ pattern: String,
        in text: String,
        options: NSRegularExpression.Options = [],
        with template: String
    ) -> String {
        let expression = regex(pattern, options: options)
        return expression.stringByReplacingMatches(
            in: text,
            options: [],
            range: fullRange(of: text),
            withTemplate: template
        )
    }

    static func all(
        _ pattern: String,
        in text: String,
        options: NSRegularExpression.Options = []
    ) -> [NSTextCheckingResult] {
        let expression = regex(pattern, options: options)
        return expression.matches(in: text, options: [], range: fullRange(of: text))
    }

    static func group(_ index: Int, in match: NSTextCheckingResult, text: String) -> String? {
        let range = match.range(at: index)
        guard range.location != NSNotFound, let swiftRange = Range(range, in: text) else { return nil }
        return String(text[swiftRange])
    }
}
