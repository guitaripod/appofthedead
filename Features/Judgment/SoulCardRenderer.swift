import UIKit
import LinkPresentation
import AppOfTheDeadCore

/// Draws the Soul Card: a story-sized (1080 × 1920) image of the verdict, made to be posted. It uses fixed type
/// sizes, never Dynamic Type, so every card looks the same wherever it lands. Like `NightPlate`, every stroke is Core
/// Graphics, so the card draws off the main thread.
nonisolated enum SoulCardRenderer {

    static let size = CGSize(width: 1080, height: 1920)

    private static let columnWidth = size.width - 180
    private static let rowTextWidth = size.width - 180 - 88 - 30
    private static let gold = PapyrusDesignSystem.Colors.Core.goldLeaf
    private static let parchment = PapyrusDesignSystem.Colors.Core.parchment

    /// The verdict as a story-sized card, drawn wherever the call lands.
    @concurrent
    static func render(_ verdict: Verdict) async -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let canvas = context.cgContext
            let light = JudgmentCopy.color(for: verdict.leadingTradition)
            backdrop(light, in: canvas)
            frame(in: canvas)
            column(verdict, in: canvas)
        }
    }

    // MARK: Sky

    /// The Judgment's night sky at story size: the deep gradient, the tradition's light rising from below and the
    /// fixed-seed field of stars.
    private static func backdrop(_ light: UIColor, in canvas: CGContext) {
        guard let sky = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [tone(0x0C0A11), tone(0x120E1C), tone(0x1A1326)].map(\.cgColor) as CFArray,
            locations: [0, 0.55, 1]
        ) else { return }
        canvas.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        let colors = [light.withAlphaComponent(0.42), light.withAlphaComponent(0.147), light.withAlphaComponent(0)]
            .map(\.cgColor) as CFArray
        guard let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1]) else { return }
        let centre = CGPoint(x: size.width / 2, y: size.height * 1.05)
        canvas.drawRadialGradient(glow, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: max(size.width, size.height) * 0.75, options: [])
        stars(in: canvas)
    }

    /// The same scatter as the live backdrop's layer field, star for star: the twinkle timings are drawn too, so the
    /// sky never jumps between renders whatever the device's motion setting.
    private static func stars(in canvas: CGContext) {
        var generator = SeededGenerator(seed: 23)
        for _ in 0..<Int(size.width * size.height / 5200) {
            let side = CGFloat.random(in: 0.8...2.0, using: &generator)
            let x = CGFloat.random(in: 0...size.width, using: &generator)
            let y = CGFloat.random(in: 0...(size.height * 0.8), using: &generator)
            let opacity = CGFloat.random(in: 0.15...0.65, using: &generator)
            canvas.setFillColor(tone(0xF3EAD8).withAlphaComponent(opacity).cgColor)
            canvas.fillEllipse(in: CGRect(x: x, y: y, width: side, height: side))
            _ = Double.random(in: 1.8...4.2, using: &generator)
            _ = Double.random(in: 0...3, using: &generator)
        }
    }

    /// The gilt frame the column hangs inside.
    private static func frame(in canvas: CGContext) {
        let border = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 44, dy: 44), cornerRadius: 44)
        gold.withAlphaComponent(0.35).setStroke()
        border.lineWidth = 2
        border.stroke()
    }

    // MARK: Column

    /// One realm's row of the verdict list, measured: its colour, its mark and its two names at the heights they take.
    private struct RealmRow {
        let color: UIColor
        let symbol: String
        let tradition: NSAttributedString
        let traditionHeight: CGFloat
        let realm: NSAttributedString
        let realmHeight: CGFloat

        /// The row's height: the taller of its well and its two names.
        var height: CGFloat { max(88, traditionHeight + 2 + realmHeight) }
    }

    /// The card's column, centred in the card with the spacing the live layout gives it: brand, mark, the soul's name
    /// and blurb, the six realms, the question and the call to the app.
    private static func column(_ verdict: Verdict, in canvas: CGContext) {
        let brand = attributed(String(localized: "App of the Dead · The Judgment").uppercased(with: .current), font: .systemFont(ofSize: 28, weight: .semibold), color: gold, kern: 5, alignment: .center)
        let lead = attributed(String(localized: "My soul is").uppercased(with: .current), font: .systemFont(ofSize: 30, weight: .semibold), color: parchment.withAlphaComponent(0.7), kern: 4, alignment: .center)
        let name = attributed(JudgmentCopy.archetypeName(verdict.archetype), font: serif(86, weight: .bold), color: gold, kern: 0, alignment: .center)
        let blurb = attributed(JudgmentCopy.archetypeDescription(verdict.archetype), font: .systemFont(ofSize: 36, weight: .regular), color: parchment.withAlphaComponent(0.82), kern: 0, alignment: .center)
        let question = attributed(String(localized: "Where will your soul go?"), font: serif(50, weight: .semibold), color: parchment, kern: 0, alignment: .center)
        let call = attributed(String(localized: "Face the Judgment in App of the Dead, free on the App Store"), font: .systemFont(ofSize: 30, weight: .medium), color: gold, kern: 0, alignment: .center)
        let realms = verdict.realms.map(realmRow)
        let rowsHeight = realms.reduce(0) { $0 + $1.height } + CGFloat(max(realms.count - 1, 0)) * 28
        let total = height(of: brand) + 70 + 190 + 46 + height(of: lead) + 12 + height(of: name) + 26
            + height(of: blurb) + 64 + rowsHeight + 70 + height(of: question) + 14 + height(of: call)
        var y = (size.height - total) / 2
        draw(brand, at: y)
        y += height(of: brand) + 70
        glyph(verdict, centre: CGPoint(x: size.width / 2, y: y + 95), in: canvas)
        y += 190 + 46
        draw(lead, at: y)
        y += height(of: lead) + 12
        draw(name, at: y)
        y += height(of: name) + 26
        draw(blurb, at: y)
        y += height(of: blurb) + 64
        for (index, row) in realms.enumerated() {
            draw(row, at: y, in: canvas)
            y += row.height + (index == realms.count - 1 ? 70 : 28)
        }
        draw(question, at: y)
        y += height(of: question) + 14
        draw(call, at: y)
    }

    /// The archetype's mark in its lit ring: the halo the live glyph's shadow casts, the ring's fill and rim, and the
    /// mark itself.
    private static func glyph(_ verdict: Verdict, centre: CGPoint, in canvas: CGContext) {
        let ring = CGRect(x: centre.x - 95, y: centre.y - 95, width: 190, height: 190)
        let haloColors = [gold.withAlphaComponent(0.07).cgColor, gold.withAlphaComponent(0).cgColor] as CFArray
        if let halo = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: haloColors, locations: [0.7, 1]) {
            canvas.drawRadialGradient(halo, startCenter: centre, startRadius: 76, endCenter: centre, endRadius: 127, options: [])
        }
        canvas.setFillColor(gold.withAlphaComponent(0.12).cgColor)
        canvas.fillEllipse(in: ring)
        let rim = UIBezierPath(ovalIn: ring)
        rim.lineWidth = 1
        gold.withAlphaComponent(0.45).setStroke()
        rim.stroke()
        if let mark = IconProvider.emblem(JudgmentCopy.archetypeSymbol(verdict.archetype), pointSize: 84, weight: .regular) {
            mark.withTintColor(gold, renderingMode: .alwaysOriginal)
                .draw(in: CGRect(x: centre.x - mark.size.width / 2, y: centre.y - mark.size.height / 2, width: mark.size.width, height: mark.size.height))
        }
    }

    /// One realm's row: its well and mark, then its two names, centred in the row's height as the live row centres them.
    private static func draw(_ row: RealmRow, at y: CGFloat, in canvas: CGContext) {
        let well = CGRect(x: 90, y: y + (row.height - 88) / 2, width: 88, height: 88)
        canvas.setFillColor(row.color.withAlphaComponent(0.15).cgColor)
        UIBezierPath(roundedRect: well, cornerRadius: 44).fill()
        if let mark = IconProvider.mark(row.symbol, pointSize: 40, weight: .medium) {
            mark.withTintColor(row.color, renderingMode: .alwaysOriginal)
                .draw(in: CGRect(x: well.midX - mark.size.width / 2, y: well.midY - mark.size.height / 2, width: mark.size.width, height: mark.size.height))
        }
        let textTop = y + (row.height - row.traditionHeight - 2 - row.realmHeight) / 2
        row.tradition.draw(with: CGRect(x: 208, y: textTop, width: rowTextWidth, height: row.traditionHeight), options: [.usesLineFragmentOrigin], context: nil)
        row.realm.draw(with: CGRect(x: 208, y: textTop + row.traditionHeight + 2, width: rowTextWidth, height: row.realmHeight), options: [.usesLineFragmentOrigin], context: nil)
    }

    /// The realm's row measured the way the live row measures it: its tradition in spaced capitals and its realm's name
    /// in the serif shrunk to one line.
    private static func realmRow(_ realm: Realm) -> RealmRow {
        let color = JudgmentCopy.color(for: realm.tradition)
        let tradition = attributed(JudgmentCopy.tradition(realm.tradition).uppercased(with: .current), font: .systemFont(ofSize: 24, weight: .bold), color: color, kern: 3, alignment: .natural)
        let name = JudgmentCopy.realmName(realm)
        let realmText = attributed(name, font: realmFont(name), color: parchment, kern: 0, alignment: .natural)
        return RealmRow(
            color: color,
            symbol: JudgmentCopy.realmSymbol(realm),
            tradition: tradition,
            traditionHeight: height(of: tradition, width: rowTextWidth),
            realm: realmText,
            realmHeight: height(of: realmText, width: .greatestFiniteMagnitude)
        )
    }

    /// The serif the realm's name sets in: the largest of 48 down that keeps it on one line beside the well, as the
    /// live row's label shrinks to 0.7 of its size.
    private static func realmFont(_ name: String) -> UIFont {
        for size in stride(from: CGFloat(48), through: 34, by: -1) {
            let font = serif(size, weight: .semibold)
            if (name as NSString).size(withAttributes: [.font: font]).width <= rowTextWidth { return font }
        }
        return serif(34, weight: .semibold)
    }

    /// Sets one centred band of the column at `y` inside the column's width.
    private static func draw(_ text: NSAttributedString, at y: CGFloat) {
        text.draw(with: CGRect(x: (size.width - columnWidth) / 2, y: y, width: columnWidth, height: height(of: text)), options: [.usesLineFragmentOrigin], context: nil)
    }

    /// Words set in `font`, `color` and `kern`, aligned as the card hangs them.
    private static func attributed(_ string: String, font: UIFont, color: UIColor, kern: CGFloat, alignment: NSTextAlignment) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        return NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color, .kern: kern, .paragraphStyle: paragraph])
    }

    /// The whole-line height `text` takes across the column.
    private static func height(of text: NSAttributedString, width: CGFloat = columnWidth) -> CGFloat {
        ceil(text.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil).height)
    }

    /// New York at a fixed story size, never scaled with Dynamic Type.
    private static func serif(_ size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        return UIFont(descriptor: base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor, size: size)
    }

    private static func tone(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// The card as a share item: the image for apps that take images, with a titled preview in the share sheet.
nonisolated final class SoulCardShareItem: NSObject, UIActivityItemSource {
    private let image: UIImage

    init(image: UIImage) {
        self.image = image
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        image
    }

    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
        image
    }

    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = String(localized: "My Soul Card")
        metadata.imageProvider = NSItemProvider(object: image)
        metadata.iconProvider = NSItemProvider(object: image)
        return metadata
    }
}