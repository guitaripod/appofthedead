import AppOfTheDeadCore
import MidgarUI
import UIKit

/// What the sidebar lists, as a plain function of `Facts`: the lesson that is next, the day's omen and the soul the
/// Judgment found, every section of the app, the paths, the books being read, the Oracle's guides, and Premium on the
/// paywall's stage, or, once everything is open, that stage's light at the sidebar's floor. The phone's drawer and the
/// iPad's column both list it.
enum AotdSidebarOutline {
    enum Identifier {
        static let now = "now"
        static let journey = "journey"
        static let lesson = "lesson"
        static let omen = "omen"
        static let judgment = "judgment"
        static let soul = "soul"
        static let mistakes = "mistakes"
        static let premiumWeek = "premiumWeek"
        static let places = "places"
        static let paths = "paths"
        static let pathPrefix = "path."
        static let reading = "reading"
        static let bookPrefix = "book."
        static let guides = "guides"
        static let guidePrefix = "guide."
        static let premium = "premium"
        static let board = "board"

        static func path(_ id: String) -> String { pathPrefix + id }
        static func book(_ id: String) -> String { bookPrefix + id }
        static func guide(_ id: String) -> String { guidePrefix + id }
    }

    /// The app's sections in the tab bar's order, which is also the order `AdaptiveNavigationContainer` keeps them in.
    enum Place: Int, CaseIterable {
        case learn, profile, oracle, library, settings

        var id: String {
            switch self {
            case .learn: "learn"
            case .profile: "profile"
            case .oracle: "oracle"
            case .library: "library"
            case .settings: "settings"
            }
        }
    }

    /// Everything the sidebar is made from, read at once so the content is a plain function of it.
    struct Facts {
        var name = ""
        var record = AotdSidebarRecord()
        var verdict: Verdict?
        var omen: Omen?
        /// Bought or lent by the Premium Week.
        var hasEverythingOpen = false
        /// Days left of a running Premium Week, for someone who owns nothing.
        var premiumWeekDaysLeft: Int?
        /// What the lifetime unlock costs, from the store; nil until it has answered.
        var price: String?
        /// The paths this person may not open yet.
        var lockedPaths: Set<String> = []
        /// False where Apple allows no on-device generation: nothing names the Oracle there.
        var showsOracle = true
        /// Counts the days, so the guides nobody asked yet take turns on the shelf.
        var day = 0
        /// The way to the bug board, which says so when an answer waits there.
        var board: MidgarSidebarItem?
        var version = ""
    }

    /// The day's question: its tradition, and whether it was answered and read right.
    struct Omen: Equatable {
        var pathName: String
        var isRight: Bool?
    }

    static let pathsAcross = 4
    static let guidesAcross = 3
    /// The free path everyone may start with.
    static let firstPath = "judaism"

    static func content(_ facts: Facts) -> MidgarSidebarContent {
        var sections: [MidgarSidebarSection] = []
        if !facts.hasEverythingOpen {
            sections.append(MidgarSidebarSection(id: Identifier.premium, items: [stage(facts)]))
        }
        sections.append(MidgarSidebarSection(id: Identifier.now, items: now(facts)))
        sections.append(MidgarSidebarSection(id: Identifier.places, items: places(facts)))
        sections += [journey(facts), paths(facts), reading(facts), guides(facts)].compactMap(\.self)
        if let board = facts.board { sections.append(MidgarSidebarSection(id: Identifier.board, items: [board])) }
        return MidgarSidebarContent(
            header: header(facts), sections: sections,
            footer: MidgarSidebarFooter(text: "\(String(localized: "App of the Dead")) \(facts.version)", symbol: "moon.stars"),
            floor: facts.hasEverythingOpen ? PaywallStage.look : nil)
    }

    private static func header(_ facts: Facts) -> MidgarSidebarHeader {
        let rank = ProfileViewModel.rankTitle(level: facts.record.level)
        return MidgarSidebarHeader(
            name: facts.name, subtitle: String(localized: "Level \(facts.record.level) · \(rank)"), avatar: facts.verdict.map(AotdSidebarArt.soul))
    }

    private static func now(_ facts: Facts) -> [MidgarSidebarItem] {
        [
            facts.premiumWeekDaysLeft.map(premiumWeek),
            lesson(facts),
            facts.omen.map { omen($0, streak: facts.record.streak) },
            facts.verdict == nil ? judgment : nil,
        ].compactMap(\.self)
    }

    /// What the person has made here so far: the soul the Judgment found and the answers worth another look.
    private static func journey(_ facts: Facts) -> MidgarSidebarSection? {
        let items = [facts.verdict.map(soul), facts.record.mistakes.map(mistakes)].compactMap(\.self)
        guard !items.isEmpty else { return nil }
        return MidgarSidebarSection(id: Identifier.journey, title: String(localized: "Your Journey"), items: items)
    }

    private static func premiumWeek(_ daysLeft: Int) -> MidgarSidebarItem {
        MidgarSidebarItem(id: Identifier.premiumWeek, kind: .status(MidgarSidebarStatus(
            symbol: "hourglass", title: String(localized: "Everything Is Open"),
            status: String(localized: "Premium Week · \(daysLeft) days left"), tint: Tint.gold)))
    }

    /// The path to go on with: the open one touched last that has a lesson left, then one whose mastery test waits, and for
    /// someone who has not begun, the tradition the Judgment sent them to while it is open to them, or else the free one.
    static func pathToGoOn(_ facts: Facts) -> AotdSidebarRecord.Path? {
        let open = facts.record.paths.filter { !facts.lockedPaths.contains($0.id) }
        return open.first { $0.isStarted && $0.next != nil }
            ?? open.first { $0.isStarted && !$0.isMastered }
            ?? open.first { $0.id == facts.verdict?.leadingTradition.pathId && !$0.isMastered }
            ?? open.first { $0.id == firstPath && !$0.isMastered }
    }

    /// The next lesson of the path to go on with, or its mastery test once every lesson is done.
    private static func lesson(_ facts: Facts) -> MidgarSidebarItem? {
        guard let path = pathToGoOn(facts) else { return nil }
        let place = path.next.map { String(localized: "Lesson \($0.number) of \(path.lessons)") }
        return MidgarSidebarItem(id: Identifier.lesson, kind: .lead(MidgarSidebarLead(
            action: path.isStarted ? String(localized: "Continue") : String(localized: "Start Path"),
            title: path.next?.title ?? String(localized: "Mastery Test"),
            detail: path.name, progress: path.isStarted ? path.progress : nil, art: AotdSidebarArt.still(ofPath: path.id),
            placeholderSymbol: "moon.stars.fill", spokenValue: [path.name, place].compactMap(\.self).joined(separator: ", "),
            tint: MidgarColor(PapyrusDesignSystem.Colors.tradition(path.color)))))
    }

    private static func omen(_ omen: Omen, streak: Int) -> MidgarSidebarItem {
        let health: MidgarSidebarStatus.Health = switch omen.isRight {
        case nil: .asking
        case true?: .good
        case false?: .trouble
        }
        return MidgarSidebarItem(id: Identifier.omen, kind: .status(MidgarSidebarStatus(
            symbol: "sparkles", health: health, title: String(localized: "Daily Omen"),
            status: omen.isRight == nil
                ? String(localized: "Waiting for your answer", comment: "Sidebar line under Daily Omen, the day's one question, until it is answered")
                : String(localized: "Answered today", comment: "Sidebar line under Daily Omen, the day's one question, once it is answered"),
            tallies: [omen.pathName] + (streak > 0 ? [String(localized: "\(streak) day streak\("")")] : []), tint: Tint.omen)))
    }

    private static func soul(_ verdict: Verdict) -> MidgarSidebarItem {
        .row(
            Identifier.soul, title: JudgmentCopy.archetypeName(verdict.archetype), symbol: "person.crop.artframe",
            art: AotdSidebarArt.soulCard(verdict), subtitle: String(localized: "Your Soul Card"))
    }

    private static var judgment: MidgarSidebarItem {
        MidgarSidebarItem(id: Identifier.judgment, kind: .offer(MidgarSidebarOffer(
            symbol: "scalemass.fill", title: String(localized: "Where will your soul go?"),
            body: String(localized: "Six traditions weigh your heart in two minutes."), action: String(localized: "Face the Judgment"),
            tint: Tint.gold)))
    }

    private static func mistakes(_ mistakes: AotdSidebarRecord.Mistakes) -> MidgarSidebarItem {
        .row(
            Identifier.mistakes, title: String(localized: "Mistake review"), symbol: "arrow.trianglehead.counterclockwise",
            badge: mistakes.count.formatted(), tint: Tint.mistakes, symbolStyle: .tile, subtitle: mistakes.pathName)
    }

    static func shownPlaces(showsOracle: Bool) -> [Place] {
        Place.allCases.filter { $0 != .oracle || showsOracle }
    }

    private static func places(_ facts: Facts) -> [MidgarSidebarItem] {
        shownPlaces(showsOracle: facts.showsOracle).map { place in
            switch place {
            case .learn: .row(place.id, title: String(localized: "Learn"), symbol: "book.fill", tint: Tint.gold)
            case .profile: .row(place.id, title: String(localized: "Profile"), symbol: "person.crop.circle.fill", tint: Tint.profile)
            case .oracle:
                .row(
                    place.id, title: String(localized: "Oracle"), symbol: "bubble.left.and.exclamationmark.bubble.right.fill", tint: Tint.oracle)
            case .library: .row(place.id, title: String(localized: "Library"), symbol: "books.vertical.fill", tint: Tint.library)
            case .settings: .row(place.id, title: String(localized: "Settings"), symbol: "gearshape.fill", tint: Tint.settings)
            }
        }
    }

    /// The walked paths with lessons left, then those whose mastery test waits, then the ones ahead with the Judgment's
    /// tradition first, then, for someone who has mastered nearly all of them, those to walk again.
    static func pathsShown(_ facts: Facts) -> [AotdSidebarRecord.Path] {
        let unmastered = facts.record.paths.filter { !$0.isMastered }
        let led = facts.verdict?.leadingTradition.pathId
        let ahead = unmastered.filter { !$0.isStarted }
        let walked = unmastered.filter(\.isStarted)
        let ordered = walked.filter { $0.next != nil } + walked.filter { $0.next == nil } + ahead.filter { $0.id == led } + ahead.filter { $0.id != led }
            + facts.record.paths.filter(\.isMastered)
        return Array(ordered.prefix(pathsAcross))
    }

    private static func paths(_ facts: Facts) -> MidgarSidebarSection? {
        let shown = pathsShown(facts)
        guard !shown.isEmpty else { return nil }
        let title = String(localized: "Twenty-two paths")
        let posters = shown.map { path in
            MidgarSidebarItem.row(
                Identifier.path(path.id), title: path.name, symbol: "moon.stars.fill", art: AotdSidebarArt.poster(path),
                spokenLabel: path.done > 0 ? "\(path.name), \(String(localized: "Lesson \(path.done) of \(path.lessons)"))" : nil,
                access: facts.lockedPaths.contains(path.id) ? .locked(feature: path.name) : .open)
        }
        return MidgarSidebarSection(id: Identifier.paths, title: title, items: [.shelf(Identifier.paths, title: title, items: posters)])
    }

    private static func reading(_ facts: Facts) -> MidgarSidebarSection? {
        guard !facts.record.books.isEmpty else { return nil }
        let books = facts.record.books.map { book in
            MidgarSidebarItem.row(
                Identifier.book(book.id), title: book.title, symbol: "book.closed.fill", art: AotdSidebarArt.cover(book),
                access: facts.lockedPaths.contains(book.pathId) ? .locked(feature: book.title) : .open,
                subtitle: String(localized: "\(Int((book.progress * 100).rounded()))% Complete"))
        }
        return MidgarSidebarSection(id: Identifier.reading, title: String(localized: "Currently Reading"), items: books)
    }

    /// The guides asked last, then the one the Judgment sent the person to, then others that take turns day by day.
    static func guidesShown(_ facts: Facts) -> [AotdSidebarRecord.Guide] {
        guard facts.showsOracle else { return [] }
        let asked = facts.record.guides.filter(\.isAsked)
        let sent = facts.record.guides.filter { !$0.isAsked && $0.id == facts.verdict?.archetype.guideDeityId }
        let rest = facts.record.guides.filter { guide in !guide.isAsked && !sent.contains(guide) }
        let turn = rest.isEmpty ? 0 : facts.day % rest.count
        return Array((asked + sent + rest[turn...] + rest[..<turn]).prefix(guidesAcross))
    }

    private static func guides(_ facts: Facts) -> MidgarSidebarSection? {
        let shown = guidesShown(facts)
        guard !shown.isEmpty else { return nil }
        let title = String(localized: "Divine guides", comment: "Sidebar heading over the gods and guardians the Oracle can speak as")
        let faces = shown.map {
            MidgarSidebarItem.row(Identifier.guide($0.id), title: $0.name, symbol: "sparkles", art: AotdSidebarArt.guide($0.id))
        }
        return MidgarSidebarSection(id: Identifier.guides, title: title, items: [.shelf(Identifier.guides, title: title, items: faces)])
    }

    /// Premium on the paywall's stage, touring what it opens: one plate and one line for each.
    private static func stage(_ facts: Facts) -> MidgarSidebarItem {
        MidgarSidebarItem(id: Identifier.premium, kind: .premium(MidgarSidebarPremium(
            name: String(localized: "App of the Dead Premium"), symbol: "crown.fill", title: String(localized: "Open Every Path"),
            body: PaywallReason.sidebar.subtitle(showsOracle: facts.showsOracle), action: String(localized: "See Plans"),
            detail: facts.price.map { String(localized: "\($0) once") }, look: PaywallStage.crownLook, cards: benefits(facts),
            tint: MidgarColor(PapyrusDesignSystem.Colors.Core.goldLeaf))))
    }

    /// The plates of the tour: a path still ahead of this person, a guide, another path and a book, so nobody is sold what
    /// they already walk.
    static func benefits(_ facts: Facts) -> [MidgarSidebarPremium.Card] {
        let locked = facts.record.paths.filter { facts.lockedPaths.contains($0.id) }
        let led = facts.verdict?.leadingTradition.pathId
        let ahead = locked.filter { !$0.isStarted }
        let plates = ahead.filter { $0.id == led } + ahead.filter { $0.id != led } + locked.filter(\.isStarted)
        let guide = facts.showsOracle ? guidesShown(facts).first : nil
        return [
            plates.first.map { .init(AotdSidebarArt.pathCard($0.id), caption: String(localized: "All 21 Learning Paths")) },
            guide.map { .init(AotdSidebarArt.guideCard($0.id), caption: String(localized: "Unlimited Oracle")) },
            plates.dropFirst().first.map { .init(AotdSidebarArt.pathCard($0.id), caption: String(localized: "Every lesson and quiz included")) },
            plates.dropFirst(2).first.map {
                .init(
                    AotdSidebarArt.bookCard(ofPath: $0.id),
                    caption: String(localized: "A book for every path", comment: "Caption under a book's cover in the sidebar: Premium opens the book of every tradition"))
            },
        ].compactMap(\.self)
    }

    /// Each place in a colour of its own, so the eye finds it before it reads the word.
    private enum Tint {
        static let gold = MidgarColor(hex: 0xE5BA5C)
        static let profile = MidgarColor(hex: 0x4FB6E8)
        static let oracle = MidgarColor(hex: 0xA98BF0)
        static let library = MidgarColor(hex: 0xF08A5D)
        static let settings = MidgarColor(hex: 0x9A97A3)
        static let omen = MidgarColor(hex: 0x9A7BE6)
        static let mistakes = MidgarColor(hex: 0xE0507E)
    }
}
