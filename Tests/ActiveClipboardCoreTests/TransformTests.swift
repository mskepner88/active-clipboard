import XCTest
@testable import ActiveClipboardCore

final class TransformTests: XCTestCase {
    func testAtLeastFiveTransforms() {
        XCTAssertGreaterThanOrEqual(TransformID.allCases.count, 5)
        let offered = Transforms.offered(
            for: Classification(primary: .plainText, tags: [.plainText]),
            text: "hello"
        )
        XCTAssertGreaterThanOrEqual(offered.count, 5)
    }

    func testPlainTextStripsHTML() {
        let output = Transforms.apply(
            .plainText,
            to: TransformContext(plainText: "<p>Hello <b>there</b></p>", html: "<p>Hello <b>there</b> &amp; co</p>")
        )
        XCTAssertEqual(output, "Hello there & co")
    }

    func testPlainTextLeavesAlreadyPlainInput() {
        let output = Transforms.apply(.plainText, to: TransformContext(plainText: "Leave me"))
        XCTAssertEqual(output, "Leave me")
    }

    func testCollapseWhitespace() {
        let output = Transforms.apply(
            .trimWhitespace,
            to: TransformContext(plainText: "  hello   \n\n\n  world  ")
        )
        XCTAssertEqual(output, "hello\n\nworld")
    }

    func testCaseTransforms() {
        XCTAssertEqual(Transforms.apply(.uppercase, to: TransformContext(plainText: "Hello World")), "HELLO WORLD")
        XCTAssertEqual(Transforms.apply(.lowercase, to: TransformContext(plainText: "Hello World")), "hello world")
        XCTAssertEqual(Transforms.apply(.titleCase, to: TransformContext(plainText: "hello world")), "Hello World")
    }

    func testCaseTransformsOnNonASCII() {
        XCTAssertEqual(Transforms.apply(.uppercase, to: TransformContext(plainText: "straße")), "STRASSE")
        XCTAssertEqual(Transforms.apply(.lowercase, to: TransformContext(plainText: "STRASSE")), "strasse")
        XCTAssertEqual(Transforms.apply(.uppercase, to: TransformContext(plainText: "Ελληνικά")), "ΕΛΛΗΝΙΚΆ")
        XCTAssertEqual(Transforms.apply(.lowercase, to: TransformContext(plainText: "ΕΛΛΗΝΙΚΆ")), "ελληνικά")
        XCTAssertEqual(Transforms.apply(.titleCase, to: TransformContext(plainText: "straße")), "Straße")
        XCTAssertEqual(Transforms.apply(.titleCase, to: TransformContext(plainText: "straße straße")), "Straße Straße")
    }

    func testTrimWhitespaceOnNonASCII() {
        let output = Transforms.apply(
            .trimWhitespace,
            to: TransformContext(plainText: "  \u{00A0}  café   \n\n\n  naïve  \t ")
        )
        XCTAssertEqual(output, "café\n\nnaïve")
    }

    func testStripURLTrackingKeepsRealQuery() {
        let input = "see https://example.com/a?utm_source=newsletter&id=2&fbclid=abc."
        let output = Transforms.apply(.stripURLTracking, to: TransformContext(plainText: input))
        XCTAssertEqual(output, "see https://example.com/a?id=2.")
    }

    func testPrettyAndMinifyJSONRoundTrip() {
        let input = #"{"b":1,"a":[2,3]}"#
        let pretty = Transforms.apply(.prettyJSON, to: TransformContext(plainText: input))
        XCTAssertTrue(pretty.contains("\n"))
        let mini = Transforms.apply(.minifyJSON, to: TransformContext(plainText: pretty))
        XCTAssertFalse(mini.contains("\n"))
        XCTAssertEqual(canonical(input), canonical(mini))
        XCTAssertEqual(canonical(input), canonical(pretty))
    }

    func testInvalidJSONIsUnchanged() {
        let input = "not json"
        XCTAssertEqual(Transforms.apply(.prettyJSON, to: TransformContext(plainText: input)), input)
        XCTAssertEqual(Transforms.apply(.minifyJSON, to: TransformContext(plainText: input)), input)
    }

    func testCodeFenceUsesLanguage() {
        let output = Transforms.apply(
            .markdownCodeFence,
            to: TransformContext(plainText: "let x = 1", language: "swift")
        )
        XCTAssertEqual(output, "```swift\nlet x = 1\n```\n")
    }

    func testBlockquote() {
        let output = Transforms.apply(.markdownBlockquote, to: TransformContext(plainText: "hello\nworld"))
        XCTAssertEqual(output, "> hello\n> world")
    }

    func testListToCommaAndBack() {
        let list = "- alpha\n- beta\n- gamma"
        let comma = Transforms.apply(.listToComma, to: TransformContext(plainText: list))
        XCTAssertEqual(comma, "alpha, beta, gamma")
        let round = Transforms.apply(.commaToList, to: TransformContext(plainText: comma))
        XCTAssertEqual(round, "- alpha\n- beta\n- gamma")
    }

    func testNumberedListToComma() {
        let output = Transforms.apply(.listToComma, to: TransformContext(plainText: "1. alpha\n2. beta"))
        XCTAssertEqual(output, "alpha, beta")
    }

    func testEmptyStringAcrossTransforms() {
        for id in TransformID.allCases {
            let output = Transforms.apply(id, to: TransformContext(plainText: ""))
            if id == .markdownCodeFence {
                XCTAssertEqual(output, "```\n\n```\n")
            } else if id == .markdownBlockquote {
                XCTAssertEqual(output, ">")
            } else {
                XCTAssertTrue(output.isEmpty, "\(id) on empty string produced \(output.debugDescription)")
            }
        }
    }

    func testUnicodeCaseTransforms() {
        XCTAssertEqual(Transforms.apply(.uppercase, to: TransformContext(plainText: "straße café")), "STRASSE CAFÉ")
        XCTAssertEqual(Transforms.apply(.lowercase, to: TransformContext(plainText: "STRASSE CAFÉ")), "strasse café")
        XCTAssertEqual(Transforms.apply(.titleCase, to: TransformContext(plainText: "naïve café")), "Naïve Café")
    }

    func testUnicodePreservedInWhitespaceAndJSON() {
        let input = "  naïve   \n\n\n   café  "
        XCTAssertEqual(Transforms.apply(.trimWhitespace, to: TransformContext(plainText: input)), "naïve\n\ncafé")
        let json = "{\"emoji\":\"🎉\",\"text\":\"naïve café\"}"
        XCTAssertEqual(Transforms.apply(.minifyJSON, to: TransformContext(plainText: json)), json)
    }

    func testSpecialCharactersInURLTrackingStrip() {
        let input = "https://example.com/a?utm_source=x&path=%2Fmy%20page?q=1"
        let output = Transforms.apply(.stripURLTracking, to: TransformContext(plainText: input))
        XCTAssertEqual(output, "https://example.com/a?path=/my%20page?q%3D1")
    }

    func testCommaListWithUnicodeAndSpecialCharacters() {
        let comma = "naïve, café, x=1+2, a;b"
        let output = Transforms.apply(.commaToList, to: TransformContext(plainText: comma))
        XCTAssertEqual(output, "- naïve\n- café\n- x=1+2\n- a;b")
    }

    func testJSONTransformsAreOfferedForJSON() {
        let offered = Transforms.offered(
            for: Classification(primary: .json, tags: [.json, .code]),
            text: #"{"a":1}"#
        )
        XCTAssertTrue(offered.contains(.prettyJSON))
        XCTAssertTrue(offered.contains(.minifyJSON))
        XCTAssertTrue(offered.contains(.stripURLTracking) == false)
    }

    private func canonical(_ text: String) -> String? {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let output = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
              let string = String(data: output, encoding: .utf8)
        else { return nil }
        return string
    }
}
