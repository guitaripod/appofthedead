import AppOfTheDeadCore
import MidgarCore
import MidgarStage
import UIKit

/// App of the Dead's paywall hero on the stage every Midgar app shares (`MidgarHeroView`): the lantern's gold light
/// from the opening with embers rising, and a hand of plates about the person. The soul the Judgment found them to
/// be hangs with the path or the deity the paywall stopped them at, the paths they have walked, and then the
/// traditions still ahead of them.
enum PaywallStage {
    static let look = MidgarHeroLook(
        atmosphere: .glow,
        palette: [0xE5BA5C, 0xFF9E45, 0x9A7BE6, 0xC4923A].map { MidgarHeroColor(hex: $0) },
        motes: .embers,
        moteCount: 48,
        arrangement: .fan,
        cardHeight: 0.86
    )

    /// The stage as the sidebar's crown shows it, where the hand passes one benefit after another.
    static let crownLook: MidgarHeroLook = {
        var crown = look
        crown.cardHeight = 0.82
        return crown
    }()

    /// How far the light reaches past the hero: to the screen's edges at the sides, to the scroll view's top, and
    /// down behind the title.
    static let bleed = UIEdgeInsets(top: topMargin, left: PapyrusDesignSystem.Spacing.large, bottom: 44, right: PapyrusDesignSystem.Spacing.large)

    /// The room above the hero, under the status bar, and the room under it before the title.
    static let topMargin: CGFloat = 4
    static let gap = PapyrusDesignSystem.Spacing.xSmall

    /// The hero's height in a paywall `viewHeight` tall, or nil where the paywall keeps its whole height for the
    /// plans: a phone held sideways and the shortest phones. The hero stands beside the close button, in the room
    /// the paywall used to leave empty above the title, so on a 375 by 812 phone it moves the plans down by 60
    /// points and the first plan and the second one's price stay above the button.
    static func height(in viewHeight: CGFloat) -> CGFloat? {
        guard viewHeight >= shortestViewWithAHero else { return nil }
        return min(200, 120 + (viewHeight - 812) * 0.2).rounded()
    }

    static let shortestViewWithAHero: CGFloat = 700

    nonisolated static let handSize = 5

    /// What the paywall stopped the person at, which takes the front of the hand.
    nonisolated enum Stop: Equatable, Sendable {
        case path(id: String)
        case deity(id: String)
    }

    /// A card that is drawn here: a tradition or a deity as its symbol and its name, lit in its own colour.
    nonisolated struct Plate: Equatable, Sendable {
        let id: String
        let mark: Mark
        let name: String
        let colorHex: String
    }

    /// What a plate shows in its ring.
    nonisolated enum Mark: Equatable, Sendable {
        /// A tradition's icon name from `aotd.json`, which `IconProvider` turns into its mark.
        case icon(String)
        /// An SF Symbol, as a deity's avatar is.
        case symbol(String)

        var name: String {
            switch self {
            case .icon(let name), .symbol(let name): name
            }
        }
    }

    static func stop(for reason: PaywallReason) -> Stop? {
        switch reason {
        case .lockedPath(let beliefSystemId): .path(id: beliefSystemId)
        case .lessonFinished(let nextPath): nextPath.map { .path(id: $0.id) }
        case .oracleLimit(let deityId, _): .deity(id: deityId)
        case .generalUpgrade, .campaign, .sidebar, .premiumWeekEnded: nil
        }
    }

    /// The person's hand: what they were stopped at in front, their soul, the paths they have walked and then the
    /// traditions in the app's own order. The plates are read and drawn off the main thread; only their colours,
    /// symbols and words are looked up here.
    static func cards(reason: PaywallReason, journey: PaywallJourney) async -> [MidgarHeroCard] {
        let stop = stop(for: reason)
        var hand = await plates(stoppedAt: stop).map(painted)
        if let verdict = journey.verdict {
            let leadsWithStop = stop != nil && !hand.isEmpty
            hand.insert(soul(of: verdict), at: leadsWithStop ? 1 : 0)
        }
        return await drawn(Array(hand.prefix(handSize)))
    }

    @concurrent
    private static func plates(stoppedAt stop: Stop?) async -> [Plate] {
        let content = ContentLoader()
        return plates(
            stoppedAt: stop, walked: walkedPaths(in: DatabaseManager.shared), beliefSystems: DatabaseManager.shared.loadBeliefSystems(),
            deities: content.loadDeities()
        )
    }

    /// The plates in the order they hang: the stop, the walked paths latest first, then every other tradition.
    nonisolated static func plates(
        stoppedAt stop: Stop?, walked: [String], beliefSystems: [BeliefSystem], deities: [String: Deity]
    ) -> [Plate] {
        var plates: [Plate] = []
        var seen = Set<String>()
        let traditions = Dictionary(beliefSystems.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let hang: (BeliefSystem) -> Void = { system in
            guard seen.insert(system.id).inserted else { return }
            plates.append(Plate(id: "path." + system.id, mark: .icon(system.icon), name: system.name, colorHex: system.color))
        }
        switch stop {
        case .path(let id):
            if let system = traditions[id] { hang(system) }
        case .deity(let id):
            if let deity = deities[id] {
                plates.append(Plate(id: "deity." + deity.id, mark: .symbol(deity.avatar), name: deity.name, colorHex: deity.color))
            }
        case nil:
            break
        }
        walked.compactMap { traditions[$0] }.forEach(hang)
        beliefSystems.forEach(hang)
        return Array(plates.prefix(handSize))
    }

    /// A card about to be drawn: what the stage calls it, and what `NightPlate` draws on it.
    nonisolated private struct Hung: Sendable {
        let id: String
        let subject: NightPlate.Subject
    }

    private static func painted(_ plate: Plate) -> Hung {
        Hung(id: plate.id, subject: NightPlate.Subject(
            mark: plate.mark.name, name: plate.name, color: PapyrusDesignSystem.Colors.tradition(plate.colorHex)))
    }

    /// The soul the Judgment found, as the Soul Card names it: its glyph and its name in gold leaf under the card's
    /// own "My soul is", lit in the colour of the tradition the verdict sends it to first. The Soul Card itself is
    /// a poster of small type that UIKit takes over a second to draw, so the hero hangs its face and not the card.
    private static func soul(of verdict: Verdict) -> Hung {
        Hung(id: "soul." + verdict.archetype.rawValue, subject: soulSubject(of: verdict))
    }

    static func soulSubject(of verdict: Verdict) -> NightPlate.Subject {
        soulSubject(verdict.archetype, light: verdict.leadingTradition)
    }

    static func soulSubject(_ archetype: SoulArchetype, light: JudgmentTradition) -> NightPlate.Subject {
        let gold = PapyrusDesignSystem.Colors.Core.goldLeaf
        return NightPlate.Subject(
            mark: JudgmentCopy.archetypeSymbol(archetype), lead: String(localized: "My soul is").uppercased(with: .current),
            name: JudgmentCopy.archetypeName(archetype), color: gold, light: JudgmentCopy.color(for: light), ink: gold)
    }

    /// The traditions the person has progress in, the one they touched last first.
    nonisolated private static func walkedPaths(in database: DatabaseManager) -> [String] {
        guard let user = database.fetchUser(), let progress = try? database.getUserProgress(userId: user.id) else { return [] }
        return Progress.pathsLatestFirst(in: progress)
    }

    @concurrent
    private static func drawn(_ hand: [Hung]) async -> [MidgarHeroCard] {
        hand.compactMap { plate in
            NightPlate.card(plate.subject).cgImage.map { MidgarHeroCard(id: plate.id, image: $0, corner: 0.06) }
        }
    }
}
