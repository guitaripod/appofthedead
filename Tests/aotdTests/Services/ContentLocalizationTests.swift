import XCTest
import AppOfTheDeadCore
@testable import aotd

final class ContentLocalizationTests: XCTestCase {
    private static let languages = ["da", "de", "es", "fi", "fr", "is", "it", "ja", "ko", "nb", "pl", "pt-BR", "sv", "zh-Hans", "zh-Hant"]
    private static let systems = [
        "egyptian-afterlife", "greek-underworld", "norse", "aztec-mictlan", "judaism", "christianity", "islam", "hinduism",
        "buddhism", "zoroastrianism", "shinto", "taoism", "sikhism", "mandaeism", "wicca", "bahai", "tenrikyo",
        "aboriginal-dreamtime", "native-american-visions", "anthroposophy", "theosophy", "swedenborgian-visions",
    ]

    private func decode<T: Decodable>(_ type: T.Type, _ name: String, language: String?) throws -> T {
        let url = try XCTUnwrap(ContentLoader.contentURL(name, in: .main, language: language), "\(name) \(language ?? "en")")
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    func testEveryLanguageShipsEveryTranslatedFile() {
        for language in Self.languages {
            for name in Self.systems + ["achievements", "path_previews"] {
                XCTAssertNotNil(Bundle.main.url(forResource: "\(name).\(language)", withExtension: "json"), "\(name).\(language).json")
            }
        }
    }

    func testATranslatedPathKeepsEveryLessonQuestionAndAnswer() throws {
        for language in Self.languages {
            for id in Self.systems {
                let english = try decode(BeliefSystem.self, id, language: nil)
                let translated = try decode(BeliefSystem.self, id, language: language)
                XCTAssertEqual(translated.id, english.id)
                XCTAssertEqual(translated.lessons.map(\.id), english.lessons.map(\.id), "\(id) \(language)")
                for (source, target) in zip(english.lessons.flatMap(\.questions) + english.masteryTest.questions,
                                            translated.lessons.flatMap(\.questions) + translated.masteryTest.questions) {
                    XCTAssertEqual(target.id, source.id)
                    XCTAssertEqual(target.type, source.type, target.id)
                    if source.type == .multipleChoice, case .string(let answer) = target.correctAnswer.value {
                        XCTAssertTrue(target.options?.contains(answer) == true, "\(target.id) \(language)")
                    }
                }
            }
        }
    }

    func testAnUntranslatedNameFallsBackToEnglish() {
        XCTAssertEqual(ContentLoader.contentURL("norse", in: .main, language: "xx")?.lastPathComponent, "norse.json")
        XCTAssertEqual(ContentLoader.contentURL("norse", in: .main, language: nil)?.lastPathComponent, "norse.json")
    }

    @MainActor
    func testChineseAndJapaneseCardsJoinWithoutSpacesAndStayShort() {
        let sentence = String(repeating: "死者の魂は冥界へ向かう", count: 3) + "。"
        let cards = LessonViewModel.cards(from: String(repeating: sentence, count: 8))
        XCTAssertGreaterThan(cards.count, 1)
        XCTAssertFalse(cards.contains { $0.contains(" ") })
        XCTAssertTrue(cards.allSatisfy { $0.count <= 140 })
        let english = LessonViewModel.cards(from: String(repeating: "The soul crosses the river. ", count: 30))
        XCTAssertTrue(english.allSatisfy { $0.count <= 280 })
        XCTAssertTrue(english.first?.contains(". The") == true)
    }
}
