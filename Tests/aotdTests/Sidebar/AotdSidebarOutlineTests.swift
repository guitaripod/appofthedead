import AppOfTheDeadCore
import MidgarUI
import XCTest
@testable import aotd

@MainActor final class AotdSidebarOutlineTests: XCTestCase {
    private typealias Record = AotdSidebarRecord
    private typealias Identifier = AotdSidebarOutline.Identifier

    private let verdict = JudgmentEngine.verdict(for: SoulRecord(scores: [.courage: 9], manner: .battle))

    private func path(_ id: String, done: Int = 0, of lessons: Int = 5, started: Bool = false, mastered: Bool = false) -> Record.Path {
        var path = Record.Path(id: id, name: id.capitalized, icon: "eye", color: "#8B4513")
        path.done = done
        path.lessons = lessons
        path.isStarted = started || done > 0
        path.isMastered = mastered
        path.next = done < lessons ? Record.Lesson(number: done + 1, title: "\(id) \(done + 1)") : nil
        return path
    }

    /// Someone who has walked two paths, reads a book, asked one guide and has answers to look at again.
    private var walker: AotdSidebarOutline.Facts {
        var record = Record()
        record.level = 4
        record.streak = 6
        record.paths = [path("egyptian-afterlife", done: 2), path("judaism", done: 5), path("norse"), path("buddhism"), path("islam"), path("shinto")]
        record.books = [Record.Book(id: "b1", pathId: "norse", title: "The Hall", progress: 0.4)]
        record.guides = [Record.Guide(id: "anubis", name: "Anubis", isAsked: true)]
            + ["charon", "hel", "odin", "yama"].map { Record.Guide(id: $0, name: $0.capitalized) }
        record.mistakes = Record.Mistakes(count: 3, pathId: "judaism", pathName: "Judaism")
        var facts = AotdSidebarOutline.Facts()
        facts.name = "Wandering Soul"
        facts.record = record
        facts.verdict = verdict
        facts.omen = AotdSidebarOutline.Omen(pathName: "Norse", isRight: nil)
        facts.lockedPaths = ["norse", "buddhism", "islam", "shinto"]
        facts.price = "$4.99"
        return facts
    }

    private func sections(_ facts: AotdSidebarOutline.Facts) -> [String] {
        AotdSidebarOutline.content(facts).sections.filter { !$0.items.isEmpty }.map(\.id)
    }

    func testEveryItemHasAnIdOfItsOwn() {
        let ids = AotdSidebarOutline.content(walker).sections.flatMap(\.items).map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "\(ids)")
        let shelved = AotdSidebarOutline.content(walker).allItems.map(\.id)
        XCTAssertEqual(Set(shelved).count, shelved.count, "\(shelved)")
    }

    func testTheSectionsRunFromNowToTheOracle() {
        XCTAssertEqual(
            sections(walker),
            [Identifier.premium, Identifier.now, Identifier.places, Identifier.journey, Identifier.paths, Identifier.reading, Identifier.guides])
    }

    func testANewSoulIsAskedToTheJudgmentAndHasNoJourneyYet() {
        var facts = AotdSidebarOutline.Facts()
        facts.record.paths = [path("judaism"), path("norse")]
        XCTAssertEqual(sections(facts), [Identifier.premium, Identifier.now, Identifier.places, Identifier.paths])
        XCTAssertNotNil(AotdSidebarOutline.content(facts).item(Identifier.judgment))
        XCTAssertNil(AotdSidebarOutline.content(walker).item(Identifier.judgment), "a judged soul is not asked again")
        XCTAssertNotNil(AotdSidebarOutline.content(walker).item(Identifier.soul))
    }

    func testThePlacesStandInTheTabBarsOrder() throws {
        let places = try XCTUnwrap(AotdSidebarOutline.content(walker).sections.first { $0.id == Identifier.places })
        XCTAssertEqual(places.items.map(\.id), AotdSidebarOutline.Place.allCases.map(\.id))
    }

    func testNothingNamesTheOracleWhereItIsWithdrawn() {
        var facts = walker
        facts.showsOracle = false
        let content = AotdSidebarOutline.content(facts)
        XCTAssertNil(content.item(AotdSidebarOutline.Place.oracle.id))
        XCTAssertNil(content.item(Identifier.guides))
        XCTAssertFalse(AotdSidebarOutline.benefits(facts).map(\.art.key).contains { $0.hasPrefix("guide") })
        XCTAssertFalse(PaywallReason.sidebar.subtitle(showsOracle: false).localizedCaseInsensitiveContains("oracle"))
    }

    func testPremiumStandsOnTheStageUntilEverythingIsOpen() {
        XCTAssertEqual(AotdSidebarOutline.content(walker).crown?.id, Identifier.premium)
        XCTAssertNil(AotdSidebarOutline.content(walker).floor)
        var owner = walker
        owner.hasEverythingOpen = true
        owner.lockedPaths = []
        XCTAssertNil(AotdSidebarOutline.content(owner).crown)
        XCTAssertNotNil(AotdSidebarOutline.content(owner).floor)
    }

    func testThePathToGoOnWithIsTheOpenOneTouchedLastThatHasALessonLeft() {
        XCTAssertEqual(AotdSidebarOutline.pathToGoOn(walker)?.id, "egyptian-afterlife")
        var facts = walker
        facts.lockedPaths.insert("egyptian-afterlife")
        XCTAssertEqual(AotdSidebarOutline.pathToGoOn(facts)?.id, "judaism", "a path that closed again is not offered")
        facts.record.paths[1].isMastered = true
        XCTAssertNil(AotdSidebarOutline.pathToGoOn(facts), "a mastered path is not started again")
    }

    func testABeginnerStartsWhereTheJudgmentSentThemWhileItIsOpen() {
        let led = verdict.leadingTradition.pathId
        var facts = AotdSidebarOutline.Facts()
        facts.record.paths = [path("judaism"), path(led)]
        facts.verdict = verdict
        XCTAssertEqual(AotdSidebarOutline.pathToGoOn(facts)?.id, led)
        facts.lockedPaths = [led]
        XCTAssertEqual(AotdSidebarOutline.pathToGoOn(facts)?.id, "judaism")
    }

    func testTheShelfOfPathsShowsTheWalkedOnesFirstAndTheMasteredLast() {
        XCTAssertEqual(AotdSidebarOutline.pathsShown(walker).prefix(2).map(\.id), ["egyptian-afterlife", "judaism"])
        XCTAssertEqual(AotdSidebarOutline.pathsShown(walker).count, AotdSidebarOutline.pathsAcross)
        var facts = AotdSidebarOutline.Facts()
        facts.record.paths = [path("judaism", done: 5, mastered: true), path("norse", done: 1), path("islam")]
        XCTAssertEqual(AotdSidebarOutline.pathsShown(facts).map(\.id), ["norse", "islam", "judaism"])
    }

    func testALockedPathOnTheShelfLeadsToThePlans() {
        let content = AotdSidebarOutline.content(walker)
        for shown in AotdSidebarOutline.pathsShown(walker) {
            XCTAssertEqual(content.item(Identifier.path(shown.id))?.access.isLocked, walker.lockedPaths.contains(shown.id), shown.id)
        }
    }

    func testTheGuidesAskedComeFirstAndTheRestTakeTurns() {
        var facts = walker
        facts.verdict = nil
        XCTAssertEqual(AotdSidebarOutline.guidesShown(facts).map(\.id), ["anubis", "charon", "hel"])
        facts.day = 3
        XCTAssertEqual(AotdSidebarOutline.guidesShown(facts).map(\.id), ["anubis", "yama", "charon"])
    }

    func testPremiumOffersPathsThisPersonHasNotBegun() {
        var facts = walker
        facts.record.paths[2] = path("norse", done: 1)
        let plates = AotdSidebarOutline.benefits(facts).map(\.art.key)
        XCTAssertEqual(plates.count, 4)
        XCTAssertFalse(plates.contains { $0.hasSuffix("norse") }, "\(plates)")
        XCTAssertFalse(plates.contains { $0.hasSuffix("judaism") }, "an open path is not sold: \(plates)")
    }

    func testTheOmenSaysWhetherItWaits() {
        func health(_ isRight: Bool?) -> MidgarSidebarStatus.Health? {
            var facts = walker
            facts.omen?.isRight = isRight
            guard case .status(let status) = AotdSidebarOutline.content(facts).item(Identifier.omen)?.kind else { return nil }
            return status.health
        }
        XCTAssertEqual(health(nil), .asking)
        XCTAssertEqual(health(true), .good)
        XCTAssertEqual(health(false), .trouble)
    }

    func testEveryPictureTheSidebarNamesIsPainted() async throws {
        DatabaseManager.shared.setContentLoader(ContentLoader())
        var facts = walker
        facts.record.guides = AotdSidebarRecord.guides(AotdSidebarArt.deities, asked: ["anubis"])
        facts.record.paths = facts.record.paths.filter { $0.id != "shinto" }
        let content = AotdSidebarOutline.content(facts)
        let art = content.allArt.union(AotdSidebarOutline.benefits(facts).map(\.art)).union([AotdSidebarArt.seeker])
        XCTAssertGreaterThan(art.count, 10)
        for picture in art {
            let image = await AotdSidebarArt.picture(for: picture)
            XCTAssertNotNil(image, "nothing paints \(picture.key)")
        }
        let nonsense = await AotdSidebarArt.picture(for: MidgarSidebarArt("poster|atlantis"))
        XCTAssertNil(nonsense)
    }

    func testEveryTraditionAndEveryGuideHasAMarkOfItsOwn() {
        for tradition in ContentLoader().loadBeliefSystems() {
            XCTAssertNotNil(IconProvider.mark(tradition.icon, pointSize: 40), "\(tradition.id) has no mark: \(tradition.icon)")
        }
        for deity in AotdSidebarArt.deities.values {
            XCTAssertNotNil(IconProvider.mark(deity.avatar, pointSize: 40), "\(deity.id) has no mark: \(deity.avatar)")
        }
        for glyph in TraditionGlyph.allCases {
            XCTAssertNotNil(IconProvider.mark(glyph.rawValue, pointSize: 40), glyph.rawValue)
        }
    }
}
