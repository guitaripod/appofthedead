import AppOfTheDeadCore
import MidgarUI
import UIKit

/// The sidebar's pictures. Each is named by a key that says all it shows, so one is drawn again only when it would look
/// different, and all of them are `NightPlate`s drawn off the main thread.
nonisolated enum AotdSidebarArt {
    private enum Kind: String {
        case poster, still, cover, guide, soul, seeker, soulCard, pathCard, guideCard, bookCard
    }

    /// Every guide of the Oracle, read once: they are the same for as long as the app runs.
    static let deities = ContentLoader().loadDeities()

    static func poster(_ path: AotdSidebarRecord.Path) -> MidgarSidebarArt {
        art(.poster, path.id, percent(path.progress), shape: .poster)
    }

    static func still(ofPath id: String) -> MidgarSidebarArt { art(.still, id, shape: .wide) }

    static func cover(_ book: AotdSidebarRecord.Book) -> MidgarSidebarArt {
        art(.cover, book.pathId, percent(book.progress), shape: .poster)
    }

    static func guide(_ id: String) -> MidgarSidebarArt { art(.guide, id, shape: .circle) }
    static func soul(_ verdict: Verdict) -> MidgarSidebarArt { soul(.soul, verdict, shape: .circle) }
    /// Someone the Judgment has not met yet.
    static let seeker = art(.seeker, "unjudged", shape: .circle)
    static func soulCard(_ verdict: Verdict) -> MidgarSidebarArt { soul(.soulCard, verdict, shape: .poster) }
    static func pathCard(_ id: String) -> MidgarSidebarArt { art(.pathCard, id, shape: .poster) }
    static func guideCard(_ id: String) -> MidgarSidebarArt { art(.guideCard, id, shape: .poster) }
    static func bookCard(ofPath id: String) -> MidgarSidebarArt { art(.bookCard, id, shape: .poster) }

    /// The picture `art` names; nil for a key that is none of ours or names something the app no longer has.
    @concurrent
    static func picture(for art: MidgarSidebarArt) async -> UIImage? {
        let parts = art.key.split(separator: separator).map(String.init)
        guard parts.count >= 2, let kind = Kind(rawValue: parts[0]) else { return nil }
        let share = parts.count > 2 ? (Double(parts[2]) ?? 0) / 100 : 0
        switch kind {
        case .poster: return tradition(parts[1]).map { NightPlate.poster($0, progress: share) }
        case .still: return tradition(parts[1]).map(NightPlate.still)
        case .cover: return tradition(parts[1]).map { NightPlate.cover($0, titled: false, progress: share) }
        case .pathCard: return tradition(parts[1]).map(NightPlate.card)
        case .bookCard: return tradition(parts[1]).map { NightPlate.cover($0, titled: true) }
        case .guide: return deity(parts[1]).map(NightPlate.medallion)
        case .guideCard: return deity(parts[1]).map(NightPlate.card)
        case .seeker: return NightPlate.medallion(NightPlate.Subject(mark: "person.fill", name: "", color: PapyrusDesignSystem.Colors.Core.goldLeaf))
        case .soul, .soulCard:
            guard parts.count > 2, let archetype = SoulArchetype(rawValue: parts[1]), let light = JudgmentTradition(rawValue: parts[2]) else {
                return nil
            }
            let subject = await PaywallStage.soulSubject(archetype, light: light)
            return kind == .soul ? NightPlate.medallion(subject) : NightPlate.card(subject)
        }
    }

    private static let separator: Character = "|"

    private static func art(_ kind: Kind, _ id: String, _ share: Int = 0, shape: MidgarSidebarArt.Shape) -> MidgarSidebarArt {
        let key = [kind.rawValue, id, share > 0 ? String(share) : nil].compactMap(\.self).joined(separator: String(separator))
        return MidgarSidebarArt(key, shape: shape)
    }

    private static func soul(_ kind: Kind, _ verdict: Verdict, shape: MidgarSidebarArt.Shape) -> MidgarSidebarArt {
        let parts = [kind.rawValue, verdict.archetype.rawValue, verdict.leadingTradition.rawValue]
        return MidgarSidebarArt(parts.joined(separator: String(separator)), shape: shape)
    }

    private static func percent(_ share: Double) -> Int { Int((min(max(share, 0), 1) * 100).rounded()) }

    private static func tradition(_ id: String) -> NightPlate.Subject? {
        DatabaseManager.shared.getBeliefSystem(by: id).map {
            NightPlate.Subject(mark: $0.icon, name: $0.name, color: PapyrusDesignSystem.Colors.tradition($0.color))
        }
    }

    private static func deity(_ id: String) -> NightPlate.Subject? {
        deities[id].map { NightPlate.Subject(mark: $0.avatar, name: $0.name, color: PapyrusDesignSystem.Colors.tradition($0.color)) }
    }
}
