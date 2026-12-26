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
        /// A tradition's icon name from `aotd.json`, which `IconProvider` turns into a symbol.
        case icon(String)
        /// An SF Symbol, as a deity's avatar is.
        case symbol(String)
    }

    static func stop(for reason: PaywallReason) -> Stop? {
        switch reason {
        case .lockedPath(let beliefSystemId): .path(id: beliefSystemId)
        case .lessonFinished(let nextPath): nextPath.map { .path(id: $0.id) }
        case .oracleLimit(let deityId, _): .deity(id: deityId)
        case .generalUpgrade, .campaign, .premiumWeekEnded: nil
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

    // MARK: The plates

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

    nonisolated private static let fallbackSymbol = "sparkles"

    private static func painted(_ plate: Plate) -> Painted {
        let color = PapyrusDesignSystem.Colors.tradition(plate.colorHex)
        let symbol = switch plate.mark {
        case .icon(let name): IconProvider.symbolName(for: name) ?? fallbackSymbol
        case .symbol(let name): name
        }
        return Painted(
            id: plate.id, symbol: symbol, lead: nil, name: plate.name, color: color, light: color,
            ink: PapyrusDesignSystem.Colors.Core.parchment
        )
    }

    /// The soul the Judgment found, as the Soul Card names it: its glyph and its name in gold leaf under the card's
    /// own "My soul is", lit in the colour of the tradition the verdict sends it to first. The Soul Card itself is
    /// a poster of small type that UIKit takes over a second to draw, so the hero hangs its face and not the card.
    private static func soul(of verdict: Verdict) -> Painted {
        let gold = PapyrusDesignSystem.Colors.Core.goldLeaf
        return Painted(
            id: "soul." + verdict.archetype.rawValue, symbol: JudgmentCopy.archetypeSymbol(verdict.archetype),
            lead: String(localized: "My soul is").uppercased(with: .current), name: JudgmentCopy.archetypeName(verdict.archetype),
            color: gold, light: JudgmentCopy.color(for: verdict.leadingTradition), ink: gold
        )
    }

    /// The traditions the person has progress in, the one they touched last first.
    nonisolated private static func walkedPaths(in database: DatabaseManager) -> [String] {
        guard let user = database.fetchUser(), let progress = try? database.getUserProgress(userId: user.id) else { return [] }
        var latest: [String: Date] = [:]
        for record in progress {
            latest[record.beliefSystemId] = max(latest[record.beliefSystemId] ?? .distantPast, record.updatedAt)
        }
        return latest.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
    }

    // MARK: Drawing

    /// A plate with everything it is drawn from: the colour of its ring and symbol, of the light that rises behind
    /// them, and of its name.
    nonisolated private struct Painted: Sendable {
        let id: String
        let symbol: String
        let lead: String?
        let name: String
        let color: UIColor
        let light: UIColor
        let ink: UIColor
    }

    @concurrent
    private static func drawn(_ hand: [Painted]) async -> [MidgarHeroCard] {
        hand.compactMap { plate in
            draw(plate).map { MidgarHeroCard(id: plate.id, image: $0, corner: 0.06) }
        }
    }

    nonisolated private static let plateSize = CGSize(width: 300, height: 450)

    /// Draws a plate the way the app draws its night screens: the deep sky, a light rising from below, a gold frame,
    /// the symbol in a lit ring and the name in the display serif.
    nonisolated private static func draw(_ plate: Painted) -> CGImage? {
        let size = plateSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let canvas = context.cgContext
            let space = CGColorSpaceCreateDeviceRGB()
            let sky = [tone(0x0C0A11).cgColor, tone(0x1E142A).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: space, colors: sky, locations: [0, 1]) {
                canvas.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            glow(plate.light, alpha: 0.5, at: CGPoint(x: size.width / 2, y: size.height * 1.05), radius: size.height * 0.78, in: canvas)
            let ring = CGRect(x: size.width / 2 - 68, y: size.height * 0.36 - 68, width: 136, height: 136)
            glow(plate.color, alpha: 0.3, at: CGPoint(x: ring.midX, y: ring.midY), radius: 128, in: canvas)
            canvas.setFillColor(plate.color.withAlphaComponent(0.14).cgColor)
            canvas.fillEllipse(in: ring)
            canvas.setStrokeColor(plate.color.withAlphaComponent(0.55).cgColor)
            canvas.setLineWidth(1.5)
            canvas.strokeEllipse(in: ring)
            let symbol = UIImage(systemName: plate.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 58, weight: .regular))
                ?? UIImage(systemName: fallbackSymbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 58, weight: .regular))
            if let symbol = symbol?.withTintColor(plate.color, renderingMode: .alwaysOriginal) {
                symbol.draw(at: CGPoint(x: ring.midX - symbol.size.width / 2, y: ring.midY - symbol.size.height / 2))
            }
            write(plate, under: ring, in: size)
            let frame = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 12, dy: 12), cornerRadius: 18)
            tone(0xE5BA5C).withAlphaComponent(0.4).setStroke()
            frame.lineWidth = 1.5
            frame.stroke()
        }
        return image.cgImage
    }

    nonisolated private static func glow(_ color: UIColor, alpha: CGFloat, at centre: CGPoint, radius: CGFloat, in canvas: CGContext) {
        let colors = [color.withAlphaComponent(alpha).cgColor, color.withAlphaComponent(0).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
        canvas.drawRadialGradient(gradient, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: radius, options: [])
    }

    /// Writes the plate's words centred under the ring: its lead, if it has one, in small spaced capitals, and its
    /// name in the largest size that fits what is left of the plate.
    nonisolated private static func write(_ plate: Painted, under ring: CGRect, in size: CGSize) {
        let width = size.width - 48
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        var top = ring.maxY + 26
        if let lead = plate.lead {
            let text = NSAttributedString(string: lead, attributes: [
                .font: UIFont.systemFont(ofSize: 18, weight: .semibold), .kern: 2.8,
                .foregroundColor: tone(0xF3EAD8).withAlphaComponent(0.72), .paragraphStyle: paragraph,
            ])
            text.draw(with: CGRect(x: 24, y: top - 6, width: width, height: 24), options: [.usesLineFragmentOrigin], context: nil)
            top += 24
        }
        let room = size.height - top - 28
        let smallest: CGFloat = 24
        for pointSize in stride(from: CGFloat(44), through: smallest, by: -2) {
            let base = UIFont.systemFont(ofSize: pointSize, weight: .bold)
            let font = base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: pointSize) } ?? base
            let text = NSAttributedString(string: plate.name, attributes: [.font: font, .foregroundColor: plate.ink, .paragraphStyle: paragraph])
            let bounds = text.boundingRect(
                with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil
            )
            guard bounds.height <= room || pointSize == smallest else { continue }
            text.draw(with: CGRect(x: 24, y: top, width: width, height: min(bounds.height + 2, room)), options: [.usesLineFragmentOrigin], context: nil)
            return
        }
    }

    nonisolated private static func tone(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1
        )
    }
}
