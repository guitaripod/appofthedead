import UIKit

/// Draws the app's night plates: a mark lit in its own colour over the deep sky, in every shape the app hangs one. The
/// paywall's hand, the sidebar's shelves and stills, the soul's portrait and the books' covers are all drawn here, so a
/// tradition looks the same wherever it is met. Everything draws off the main thread.
nonisolated enum NightPlate {

    /// What a plate is about: its mark (an SF Symbol, a tradition's icon or a `TraditionGlyph`), its words, the colour of
    /// the mark, of the light that rises behind it, and of its name.
    struct Subject: Sendable {
        var mark: String
        var lead: String?
        var name: String
        var color: UIColor
        var light: UIColor
        var ink: UIColor

        init(mark: String, lead: String? = nil, name: String, color: UIColor, light: UIColor? = nil, ink: UIColor? = nil) {
            self.mark = mark
            self.lead = lead
            self.name = name
            self.color = color
            self.light = light ?? color
            self.ink = ink ?? NightPlate.parchment
        }
    }

    static let parchment = tone(0xF3EAD8)
    private static let gold = tone(0xE5BA5C)
    private static let night = tone(0x0C0A11)
    private static let dusk = tone(0x1E142A)
    private static let fallbackMark = "sparkles"

    static let cardSize = CGSize(width: 300, height: 450)
    static let posterSize = CGSize(width: 200, height: 300)
    static let coverSize = CGSize(width: 300, height: 450)
    static let stillSize = CGSize(width: 640, height: 360)
    static let medallionSide: CGFloat = 220

    /// A tall card with the mark in a lit ring and the name under it, as the paywall's hero hangs it.
    static func card(_ subject: Subject) -> UIImage {
        render(cardSize) { canvas in
            let size = cardSize
            sky(size, in: canvas)
            glow(subject.light, alpha: 0.5, at: CGPoint(x: size.width / 2, y: size.height * 1.05), radius: size.height * 0.78, in: canvas)
            let ring = square(136, around: CGPoint(x: size.width / 2, y: size.height * 0.36))
            medal(subject, in: ring, markShare: 0.43, canvas: canvas)
            write(subject, under: ring, in: size)
            frame(size, inset: 12, radius: 18, width: 1.5, alpha: 0.4)
        }
    }

    /// The card without its words, its mark as large as the plate allows, for a place that writes the name under it.
    /// `progress`, once there is any, lights that much of the mark's ring.
    static func poster(_ subject: Subject, progress: Double = 0) -> UIImage {
        render(posterSize) { canvas in
            let size = posterSize
            sky(size, in: canvas)
            glow(subject.light, alpha: 0.62, at: CGPoint(x: size.width / 2, y: size.height * 1.02), radius: size.height * 0.8, in: canvas)
            stars(in: CGRect(origin: .zero, size: size), count: 26, seed: seed(of: subject), canvas: canvas)
            let ring = square(134, around: CGPoint(x: size.width / 2, y: size.height * 0.46))
            medal(subject, in: ring, markShare: 0.52, canvas: canvas)
            light(progress, of: ring, color: subject.color)
            frame(size, inset: 9, radius: 13, width: 2, alpha: 0.5)
        }
    }

    /// A wide still: the mark as a moon over black water, its light lying on the waves.
    static func still(_ subject: Subject) -> UIImage {
        render(stillSize) { canvas in
            let size = stillSize
            let horizon = size.height * 0.7
            let moon = CGPoint(x: size.width / 2, y: size.height * 0.4)
            sky(size, in: canvas)
            glow(subject.light, alpha: 0.6, at: CGPoint(x: moon.x, y: horizon), radius: size.width * 0.52, in: canvas)
            stars(in: CGRect(x: 0, y: 0, width: size.width, height: horizon), count: 90, seed: seed(of: subject), canvas: canvas)
            orbits(around: moon, color: subject.color, canvas: canvas)
            medal(subject, in: square(176, around: moon), markShare: 0.56, canvas: canvas)
            water(from: horizon, under: moon.x, color: subject.color, in: size, canvas: canvas)
        }
    }

    /// The mark alone on a lit disc that fills its square, to be cropped round: a deity's face, the soul's portrait.
    static func medallion(_ subject: Subject) -> UIImage {
        let size = CGSize(width: medallionSide, height: medallionSide)
        return render(size) { canvas in
            fill([night, dusk], size, in: canvas)
            glow(subject.light, alpha: 0.75, at: CGPoint(x: size.width / 2, y: size.height), radius: size.height * 0.95, in: canvas)
            glow(subject.color, alpha: 0.3, at: CGPoint(x: size.width / 2, y: size.height / 2), radius: size.height * 0.5, in: canvas)
            draw(subject.mark, side: size.width * 0.46, at: CGPoint(x: size.width / 2, y: size.height / 2), color: subject.color)
            let rim = UIBezierPath(ovalIn: CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4))
            subject.color.withAlphaComponent(0.6).setStroke()
            rim.lineWidth = 5
            rim.stroke()
        }
    }

    /// A bound book: cloth in the tradition's colour, a spine in shadow, a gilt frame and the mark stamped in gold, with
    /// the title set under it unless whoever shows the cover writes it beside. `progress`, once there is any, runs as a
    /// ribbon of gold along the foot.
    static func cover(_ subject: Subject, titled: Bool, progress: Double = 0) -> UIImage {
        render(coverSize) { canvas in
            let size = coverSize
            fill([subject.color.mixed(with: night, 0.42), subject.color.mixed(with: night, 0.74)], size, in: canvas)
            glow(parchment, alpha: 0.14, at: CGPoint(x: size.width * 0.72, y: 0), radius: size.height * 0.62, in: canvas)
            spine(size, in: canvas)
            let gilt = CGRect(x: 40, y: 18, width: size.width - 58, height: size.height - 36)
            for (inset, width, alpha) in [(0, 2.5, 0.85), (8, 1, 0.55)] as [(CGFloat, CGFloat, CGFloat)] {
                let border = UIBezierPath(roundedRect: gilt.insetBy(dx: inset, dy: inset), cornerRadius: 8)
                gold.withAlphaComponent(alpha).setStroke()
                border.lineWidth = width
                border.stroke()
            }
            let centre = CGPoint(x: gilt.midX, y: titled ? size.height * 0.31 : size.height * 0.45)
            let side: CGFloat = titled ? 92 : 132
            glow(gold, alpha: 0.2, at: centre, radius: side, in: canvas)
            draw(subject.mark, side: side, at: centre, color: gold)
            ribbon(progress, in: gilt)
            guard titled else { return }
            let room = CGRect(x: gilt.minX + 20, y: size.height * 0.5, width: gilt.width - 40, height: size.height * 0.4)
            fit(subject.name, in: room, sizes: (34, 18), color: parchment)
        }
    }

    private static func render(_ size: CGSize, _ body: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { body($0.cgContext) }
    }

    private static func square(_ side: CGFloat, around centre: CGPoint) -> CGRect {
        CGRect(x: centre.x - side / 2, y: centre.y - side / 2, width: side, height: side)
    }

    private static func sky(_ size: CGSize, in canvas: CGContext) {
        fill([night, dusk], size, in: canvas)
    }

    private static func fill(_ colors: [UIColor], _ size: CGSize, in canvas: CGContext) {
        guard let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: nil) else { return }
        canvas.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
    }

    private static func glow(_ color: UIColor, alpha: CGFloat, at centre: CGPoint, radius: CGFloat, in canvas: CGContext) {
        let colors = [color.withAlphaComponent(alpha).cgColor, color.withAlphaComponent(0).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
        canvas.drawRadialGradient(gradient, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: radius, options: [])
    }

    /// The mark in a ring of its own light.
    private static func medal(_ subject: Subject, in ring: CGRect, markShare: CGFloat, canvas: CGContext) {
        let centre = CGPoint(x: ring.midX, y: ring.midY)
        glow(subject.color, alpha: 0.3, at: centre, radius: ring.width * 0.94, in: canvas)
        canvas.setFillColor(subject.color.withAlphaComponent(0.14).cgColor)
        canvas.fillEllipse(in: ring)
        canvas.setStrokeColor(subject.color.withAlphaComponent(0.6).cgColor)
        canvas.setLineWidth(ring.width / 90)
        canvas.strokeEllipse(in: ring)
        draw(subject.mark, side: ring.width * markShare, at: centre, color: subject.color)
    }

    /// Draws the mark `name` so its longer side is `side`, centred on `centre`.
    private static func draw(_ name: String, side: CGFloat, at centre: CGPoint, color: UIColor) {
        guard let mark = IconProvider.mark(name, pointSize: side, weight: .regular) ?? IconProvider.mark(fallbackMark, pointSize: side) else { return }
        let scale = side / max(mark.size.width, mark.size.height)
        let size = CGSize(width: mark.size.width * scale, height: mark.size.height * scale)
        mark.withTintColor(color, renderingMode: .alwaysOriginal)
            .draw(in: CGRect(x: centre.x - size.width / 2, y: centre.y - size.height / 2, width: size.width, height: size.height))
    }

    /// The share of the ring already walked, from its top and round with the clock.
    private static func light(_ progress: Double, of ring: CGRect, color: UIColor) {
        guard progress > 0 else { return }
        let arc = UIBezierPath(
            arcCenter: CGPoint(x: ring.midX, y: ring.midY), radius: ring.width / 2, startAngle: -.pi / 2,
            endAngle: -.pi / 2 + 2 * .pi * CGFloat(min(progress, 1)), clockwise: true)
        arc.lineWidth = 9
        arc.lineCapStyle = .round
        color.setStroke()
        arc.stroke()
    }

    private static func ribbon(_ progress: Double, in gilt: CGRect) {
        guard progress > 0 else { return }
        let track = CGRect(x: gilt.minX + 24, y: gilt.maxY - 40, width: gilt.width - 48, height: 10)
        var read = track
        read.size.width = max(track.height, track.width * CGFloat(min(progress, 1)))
        for (bar, color) in [(track, night.withAlphaComponent(0.55)), (read, gold)] {
            color.setFill()
            UIBezierPath(roundedRect: bar, cornerRadius: bar.height / 2).fill()
        }
    }

    private static func frame(_ size: CGSize, inset: CGFloat, radius: CGFloat, width: CGFloat, alpha: CGFloat) {
        let frame = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset), cornerRadius: radius)
        gold.withAlphaComponent(alpha).setStroke()
        frame.lineWidth = width
        frame.stroke()
    }

    /// The same sky every time for the same subject, and another for another.
    private static func seed(of subject: Subject) -> UInt64 {
        subject.mark.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }

    private static func stars(in area: CGRect, count: Int, seed: UInt64, canvas: CGContext) {
        var random = seed
        let next = { () -> CGFloat in
            random = random &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat(random >> 40) / CGFloat(1 << 24)
        }
        for _ in 0..<count {
            let place = CGPoint(x: area.minX + next() * area.width, y: area.minY + next() * area.height)
            let radius = 0.6 + next() * 1.3
            canvas.setFillColor(parchment.withAlphaComponent(0.18 + next() * 0.5).cgColor)
            canvas.fillEllipse(in: square(radius * 2, around: place))
        }
    }

    private static func orbits(around centre: CGPoint, color: UIColor, canvas: CGContext) {
        for (step, radius) in ([122, 162, 208] as [CGFloat]).enumerated() {
            canvas.setStrokeColor(color.withAlphaComponent(0.26 - CGFloat(step) * 0.07).cgColor)
            canvas.setLineWidth(1.5)
            canvas.strokeEllipse(in: square(radius * 2, around: centre))
        }
    }

    /// Black water from `horizon` down, with the light above it broken into bars that widen toward the viewer.
    private static func water(from horizon: CGFloat, under x: CGFloat, color: UIColor, in size: CGSize, canvas: CGContext) {
        let depth = size.height - horizon
        canvas.setFillColor(night.withAlphaComponent(0.82).cgColor)
        canvas.fill(CGRect(x: 0, y: horizon, width: size.width, height: depth))
        canvas.setFillColor(color.withAlphaComponent(0.5).cgColor)
        canvas.fill(CGRect(x: 0, y: horizon - 0.75, width: size.width, height: 1.5))
        for wave in 0..<9 {
            let share = CGFloat(wave) / 9
            let width = 90 + share * 190 + (wave.isMultiple(of: 2) ? 34 : 0)
            let bar = CGRect(x: x - width / 2, y: horizon + 7 + share * depth, width: width, height: 1.6 + share * 2.6)
            color.withAlphaComponent(0.62 - share * 0.44).setFill()
            UIBezierPath(roundedRect: bar, cornerRadius: bar.height / 2).fill()
        }
    }

    private static func spine(_ size: CGSize, in canvas: CGContext) {
        let shades: [(CGFloat, CGFloat)] = [(0, 0.5), (0.35, 0.12), (0.8, 0.42), (1, 0)]
        guard let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: shades.map { UIColor.black.withAlphaComponent($0.1).cgColor } as CFArray,
            locations: shades.map(\.0)) else { return }
        canvas.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 32, y: 0), options: [])
    }

    /// Writes the plate's words centred under the ring: its lead, if it has one, in small spaced capitals, and its name
    /// in the largest size that fits what is left of the plate.
    private static func write(_ subject: Subject, under ring: CGRect, in size: CGSize) {
        var top = ring.maxY + 26
        if let lead = subject.lead {
            let text = NSAttributedString(string: lead, attributes: [
                .font: UIFont.systemFont(ofSize: 18, weight: .semibold), .kern: 2.8,
                .foregroundColor: parchment.withAlphaComponent(0.72), .paragraphStyle: centred,
            ])
            text.draw(with: CGRect(x: 24, y: top - 6, width: size.width - 48, height: 24), options: [.usesLineFragmentOrigin], context: nil)
            top += 24
        }
        fit(subject.name, in: CGRect(x: 24, y: top, width: size.width - 48, height: size.height - top - 28), sizes: (44, 24), color: subject.ink)
    }

    private static var centred: NSParagraphStyle {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        return paragraph
    }

    /// Sets `text` in the display serif at the largest of `sizes` that fits `room` with every word whole.
    private static func fit(_ text: String, in room: CGRect, sizes: (largest: CGFloat, smallest: CGFloat), color: UIColor) {
        for pointSize in stride(from: sizes.largest, through: sizes.smallest, by: -2) {
            let base = UIFont.systemFont(ofSize: pointSize, weight: .bold)
            let font = base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: pointSize) } ?? base
            let set = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: centred])
            let bounds = set.boundingRect(
                with: CGSize(width: room.width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil)
            let widestWord = text.split(whereSeparator: \.isWhitespace).map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
            guard bounds.height <= room.height && widestWord <= room.width || pointSize == sizes.smallest else { continue }
            set.draw(
                with: CGRect(x: room.minX, y: room.minY, width: room.width, height: min(bounds.height + 2, room.height)),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
            return
        }
    }

    private static func tone(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension UIColor {
    /// This colour with `share` of `other` mixed into it.
    nonisolated func mixed(with other: UIColor, _ share: CGFloat) -> UIColor {
        var from = (r: CGFloat(0), g: CGFloat(0), b: CGFloat(0), a: CGFloat(0))
        var to = from
        getRed(&from.r, green: &from.g, blue: &from.b, alpha: &from.a)
        other.getRed(&to.r, green: &to.g, blue: &to.b, alpha: &to.a)
        return UIColor(
            red: from.r + (to.r - from.r) * share, green: from.g + (to.g - from.g) * share, blue: from.b + (to.b - from.b) * share,
            alpha: from.a + (to.a - from.a) * share)
    }
}
