import XCTest
import UIKit
@testable import aotd

@MainActor final class OracleTextFormatterTests: XCTestCase {

    private let font = UIFont.systemFont(ofSize: 16)
    private let color = UIColor.black

    private func render(_ text: String) -> NSAttributedString {
        OracleTextFormatter.attributedText(from: text, font: font, color: color)
    }

    private func traits(of text: NSAttributedString, at substring: String) -> UIFontDescriptor.SymbolicTraits {
        let range = (text.string as NSString).range(of: substring)
        XCTAssertNotEqual(range.location, NSNotFound, "\(substring) missing from \(text.string)")
        let font = text.attribute(.font, at: range.location, effectiveRange: nil) as? UIFont
        return font?.fontDescriptor.symbolicTraits ?? []
    }

    func testPlainTextPassesThroughUnchanged() {
        let text = "The heart is weighed.\n\nThen the Duat opens."
        XCTAssertEqual(render(text).string, text)
    }

    /// Lines without markup skip the Markdown reader, so they must come out exactly as it would have left them.
    func testPlainLinesReadAsTheMarkdownReaderReadsThem() throws {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible)
        for line in [
            "Ma'at weighs the heart, and Thoth writes.", "  Two spaces lead, and two follow.  ", "1. First, the river",
            "See https://midgarcorp.cc for more", "50% (or so) of $4.99; #1 = \"best\" | a:b", "死者の国へ、ようこそ", "Ä ö å 🪶",
        ] {
            let parsed = try AttributedString(markdown: line, options: options)
            XCTAssertEqual(render(line).string, String(parsed.characters))
            XCTAssertTrue(parsed.runs.allSatisfy { ($0.inlinePresentationIntent ?? []).isEmpty })
        }
    }

    func testEmphasisBecomesItalicWithoutAsterisks() {
        let rendered = render("Your *ka* endures.")
        XCTAssertEqual(rendered.string, "Your ka endures.")
        XCTAssertTrue(traits(of: rendered, at: "ka").contains(.traitItalic))
        XCTAssertFalse(traits(of: rendered, at: "Your").contains(.traitItalic))
    }

    func testStrongEmphasisBecomesBold() {
        let rendered = render("Face **the scales** of Ma'at.")
        XCTAssertEqual(rendered.string, "Face the scales of Ma'at.")
        XCTAssertTrue(traits(of: rendered, at: "the scales").contains(.traitBold))
    }

    func testHeadingLosesHashesAndIsBold() {
        let rendered = render("## The Journey\nIt begins.")
        XCTAssertEqual(rendered.string, "The Journey\nIt begins.")
        XCTAssertTrue(traits(of: rendered, at: "The Journey").contains(.traitBold))
    }

    func testListMarkersBecomeBullets() {
        XCTAssertEqual(render("- the ka\n* the ba\n  + the name").string, "• the ka\n• the ba\n  • the name")
    }

    func testHashtagWithoutSpaceIsNotAHeading() {
        XCTAssertEqual(render("#Duat").string, "#Duat")
    }

    func testUnclosedMarkerDuringStreamingStaysLiteral() {
        XCTAssertEqual(render("The **weighing").string, "The **weighing")
    }

    func testEveryRunCarriesTheRequestedColor() {
        let rendered = render("A *b* **c**\n- d")
        rendered.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: rendered.length)) { value, _, _ in
            XCTAssertEqual(value as? UIColor, color)
        }
    }

    private func renderStreaming(_ text: String) -> NSAttributedString {
        render(OracleTextFormatter.streamingSafe(text))
    }

    func testStreamingBoldShowsBoldBeforeItCloses() {
        let rendered = renderStreaming("Face **the sca")
        XCTAssertEqual(rendered.string, "Face the sca")
        XCTAssertTrue(traits(of: rendered, at: "the sca").contains(.traitBold))
    }

    func testStreamingDropsAMarkerThatOpensNothingYet() {
        XCTAssertEqual(renderStreaming("Face **").string, "Face ")
        XCTAssertEqual(renderStreaming("*").string, "")
    }

    func testStreamingItalicsAndCodeClose() {
        let italic = renderStreaming("Your *ka")
        XCTAssertEqual(italic.string, "Your ka")
        XCTAssertTrue(traits(of: italic, at: "ka").contains(.traitItalic))
        XCTAssertEqual(renderStreaming("use `co").string, "use co")
    }

    func testStreamingClosesOnlyTheLastLineAndKeepsBullets() {
        let rendered = renderStreaming("Done.\n* item with **bo")
        XCTAssertEqual(rendered.string, "Done.\n• item with bo")
        XCTAssertTrue(traits(of: rendered, at: "bo").contains(.traitBold))
    }

    func testStreamingLeavesArithmeticAlone() {
        XCTAssertEqual(OracleTextFormatter.streamingSafe("5 * 3 = 15 and"), "5 * 3 = 15 and")
    }

    func testStreamingLeavesFinishedMarkupAlone() {
        let text = "**Ma'at** weighs *every* heart."
        XCTAssertEqual(OracleTextFormatter.streamingSafe(text), text)
    }
}
