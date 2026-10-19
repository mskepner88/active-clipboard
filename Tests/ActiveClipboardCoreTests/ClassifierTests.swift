import XCTest
@testable import ActiveClipboardCore

final class ClassifierTests: XCTestCase {
    func testURL() {
        let result = Classifier.classify(ClipInput(plainText: "https://example.com/docs"))
        XCTAssertEqual(result.primary, .url)
        XCTAssertTrue(result.tags.contains(.url))
        XCTAssertFalse(result.isSensitive)
    }

    func testEmail() {
        let result = Classifier.classify(ClipInput(plainText: "ada@example.com"))
        XCTAssertEqual(result.primary, .email)
    }

    func testPhone() {
        let result = Classifier.classify(ClipInput(plainText: "+1 (415) 555-1212"))
        XCTAssertEqual(result.primary, .phone)
        XCTAssertTrue(result.tags.contains(.phone))
    }

    func testDateIsNotAPhone() {
        let result = Classifier.classify(ClipInput(plainText: "2026-10-16"))
        XCTAssertEqual(result.primary, .date)
        XCTAssertFalse(result.tags.contains(.phone))
    }

    func testWrittenDate() {
        let result = Classifier.classify(ClipInput(plainText: "October 16, 2026"))
        XCTAssertEqual(result.primary, .date)
    }

    func testNumber() {
        let result = Classifier.classify(ClipInput(plainText: "1,234.50"))
        XCTAssertEqual(result.primary, .number)
    }

    func testHexColorExpandsShortForm() {
        let result = Classifier.classify(ClipInput(plainText: "#f80"))
        XCTAssertEqual(result.primary, .color)
        XCTAssertEqual(result.colorHex, "#FF8800")
    }

    func testRGBColor() {
        let result = Classifier.classify(ClipInput(plainText: "rgb(255, 136, 0)"))
        XCTAssertEqual(result.primary, .color)
        XCTAssertEqual(result.colorHex, "#FF8800")
    }

    func testHSLColor() {
        let result = Classifier.classify(ClipInput(plainText: "hsl(0, 100%, 50%)"))
        XCTAssertEqual(result.primary, .color)
        XCTAssertEqual(result.colorHex, "#FF0000")
    }

    func testJSONIsAlsoCode() {
        let result = Classifier.classify(ClipInput(plainText: #"{"b":1,"a":[2,3]}"#))
        XCTAssertEqual(result.primary, .json)
        XCTAssertTrue(result.tags.contains(.code))
        XCTAssertEqual(result.language, "json")
    }

    func testSwiftCodeLanguage() {
        let source = """
        import Foundation

        func hello() -> String {
            let name: String = "Ada"
            return name
        }
        """
        let result = Classifier.classify(ClipInput(plainText: source))
        XCTAssertEqual(result.primary, .code)
        XCTAssertEqual(result.language, "swift")
    }

    func testPythonCodeLanguage() {
        let source = """
        def greet():
            print("hi")
        """
        let result = Classifier.classify(ClipInput(plainText: source))
        XCTAssertEqual(result.primary, .code)
        XCTAssertEqual(result.language, "python")
        XCTAssertFalse(result.tags.contains(.markdown))
    }

    func testGoPackage() {
        let source = """
        package main

        func main() {
            fmt.Println("hi")
        }
        """
        let result = Classifier.classify(ClipInput(plainText: source))
        XCTAssertEqual(result.language, "go")
    }

    func testMarkdownDocument() {
        let text = """
        # Title

        Hello **world** and [docs](https://example.com).
        """
        let result = Classifier.classify(ClipInput(plainText: text))
        XCTAssertEqual(result.primary, .markdown)
        XCTAssertTrue(result.tags.contains(.url))
    }

    func testFilePath() {
        let result = Classifier.classify(ClipInput(plainText: "/Users/matt/Desktop/notes.txt"))
        XCTAssertEqual(result.primary, .filePath)
    }

    func testPlainText() {
        let result = Classifier.classify(ClipInput(plainText: "just a sentence about lunch"))
        XCTAssertEqual(result.primary, .plainText)
    }

    func testImageWithoutText() {
        let result = Classifier.classify(ClipInput(hasImage: true))
        XCTAssertEqual(result.primary, .image)
        XCTAssertEqual(result.tags, [.image])
    }

    func testFileReferences() {
        let result = Classifier.classify(ClipInput(filePaths: ["/tmp/a.txt", "/tmp/b.txt"]))
        XCTAssertEqual(result.primary, .file)
        XCTAssertTrue(result.tags.contains(.file))
    }

    func testStandaloneSecretIsSensitivePrimary() {
        let result = Classifier.classify(ClipInput(plainText: "AKIAIOSFODNN7EXAMPLE"))
        XCTAssertEqual(result.primary, .sensitive)
        XCTAssertTrue(result.isSensitive)
        XCTAssertEqual(result.secretKind, "awsAccessKey")
    }

    func testSecretInsideProseStaysTextAndIsFlagged() {
        let result = Classifier.classify(
            ClipInput(plainText: "please rotate AKIAIOSFODNN7EXAMPLE before Friday's review meeting")
        )
        XCTAssertTrue(result.isSensitive)
        XCTAssertNotEqual(result.primary, .sensitive)
        XCTAssertTrue(result.tags.contains(.sensitive))
    }

    func testEmptyInputClassifiesAsPlainText() {
        for input in [ClipInput(), ClipInput(plainText: "")] {
            let result = Classifier.classify(input)
            XCTAssertEqual(result.primary, .plainText)
            XCTAssertFalse(result.isSensitive)
            XCTAssertNil(result.language)
            XCTAssertNil(result.colorHex)
        }
    }

    func testWhitespaceOnlyInputClassifiesAsPlainText() {
        for whitespace in ["   ", "\n\t \r\n", "\u{00A0}\u{2007}\u{202F}"] {
            let result = Classifier.classify(ClipInput(plainText: whitespace))
            XCTAssertEqual(result.primary, .plainText)
            XCTAssertFalse(result.isSensitive)
        }
    }

    func testWhitespaceWithImagePrefersImage() {
        let result = Classifier.classify(ClipInput(plainText: "  \n ", hasImage: true))
        XCTAssertEqual(result.primary, .image)
    }

    func testUnicodeTextStaysPlainText() {
        for text in ["Grüße, Straße!", "你好世界", "مرحبا بالعالم", "🎉🚀", "e\u{0301}xample"] {
            let result = Classifier.classify(ClipInput(plainText: text))
            XCTAssertEqual(result.primary, .plainText)
            XCTAssertFalse(result.isSensitive)
        }
    }

    func testUnicodeURLStillClassifiesAsURL() {
        let result = Classifier.classify(ClipInput(plainText: "https://exämple.com/päth"))
        XCTAssertEqual(result.primary, .url)
    }

    func testUnicodeJSONStillClassifiesAsJSON() {
        let result = Classifier.classify(ClipInput(plainText: "{\"key\": \"café\"}"))
        XCTAssertEqual(result.primary, .json)
        XCTAssertEqual(result.language, "json")
    }
}
