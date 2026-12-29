import CoreGraphics
import CoreText
import Foundation

/// The mark of a tradition that SF Symbols has none for, drawn as vectors on a square of 100 by 100 points with y
/// growing downward, in the context's own fill and stroke colour. Every mark keeps the same visual weight and stays
/// inside the square, so any of them can stand where another did.
nonisolated enum TraditionGlyph: String, CaseIterable {
    case starOfDavid = "star_of_david"
    case cross
    case starAndCrescent = "star_and_crescent"
    case om
    case dharmaWheel = "dharma_wheel"
    case khanda
    case ankh
    case skull
    case toriiGate = "torii_gate"
    case yinYang = "yin_yang"
    case tripleGoddess = "triple_goddess"
    case ninePointedStar = "nine_pointed_star"
    case sacredFan = "sacred_fan"
    case boomerang
    case mjolnir
    case dreamcatcher
    case flowerOfLife = "flower_of_life"
    case sealOfTheosophy = "seal_of_theosophy"
    /// The balance the Judgment weighs a heart on.
    case scales
    /// The feather of truth in its other pan.
    case feather
    /// The light the Lantern-Bearer holds up for others.
    case lantern

    static let side: CGFloat = 100

    func draw(in context: CGContext) {
        context.saveGState()
        context.setLineCap(.round)
        context.setLineJoin(.round)
        switch self {
        case .starOfDavid: Self.hexagram(in: context, radius: 42, width: 7)
        case .cross: Self.latinCross(in: context)
        case .starAndCrescent: Self.starAndCrescent(in: context)
        case .om: Self.syllable("\u{0950}", in: context)
        case .dharmaWheel: Self.dharmaWheel(in: context)
        case .khanda: Self.khanda(in: context)
        case .ankh: Self.ankh(in: context)
        case .skull: Self.skull(in: context)
        case .toriiGate: Self.toriiGate(in: context)
        case .yinYang: Self.yinYang(in: context)
        case .tripleGoddess: Self.tripleGoddess(in: context)
        case .ninePointedStar: Self.ninePointedStar(in: context)
        case .sacredFan: Self.sacredFan(in: context)
        case .boomerang: Self.boomerang(in: context)
        case .mjolnir: Self.mjolnir(in: context)
        case .dreamcatcher: Self.dreamcatcher(in: context)
        case .flowerOfLife: Self.flowerOfLife(in: context)
        case .sealOfTheosophy: Self.sealOfTheosophy(in: context)
        case .scales: Self.scales(in: context)
        case .feather: Self.feather(in: context)
        case .lantern: Self.lantern(in: context)
        }
        context.restoreGState()
    }

    private static let middle = CGPoint(x: 50, y: 50)

    /// The point `radius` away from `centre`, `turn` of the way round clockwise from the top.
    private static func point(_ turn: CGFloat, _ radius: CGFloat, from centre: CGPoint = middle) -> CGPoint {
        CGPoint(x: centre.x + sin(turn * 2 * .pi) * radius, y: centre.y - cos(turn * 2 * .pi) * radius)
    }

    private static func polygon(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        return path
    }

    private static func circle(_ centre: CGPoint, _ radius: CGFloat) -> CGRect {
        CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2)
    }

    private static func stroke(_ path: CGPath, _ width: CGFloat, in context: CGContext) {
        context.setLineWidth(width)
        context.addPath(path)
        context.strokePath()
    }

    private static func line(_ from: CGPoint, _ to: CGPoint, _ width: CGFloat, in context: CGContext) {
        context.setLineWidth(width)
        context.move(to: from)
        context.addLine(to: to)
        context.strokePath()
    }

    private static func hexagram(in context: CGContext, radius: CGFloat, width: CGFloat) {
        for offset in [0, 0.5] as [CGFloat] {
            stroke(polygon((0..<3).map { point(offset + CGFloat($0) / 3, radius) }), width, in: context)
        }
    }

    private static func latinCross(in context: CGContext) {
        context.fill([
            CGRect(x: 43, y: 8, width: 14, height: 84),
            CGRect(x: 20, y: 28, width: 60, height: 14),
        ])
    }

    private static func starAndCrescent(in context: CGContext) {
        let moon = CGPath(ellipseIn: circle(CGPoint(x: 43, y: 50), 38), transform: nil)
        let shadow = CGPath(ellipseIn: circle(CGPoint(x: 55, y: 50), 31), transform: nil)
        context.addPath(moon.subtracting(shadow))
        context.fillPath()
        let centre = CGPoint(x: 72, y: 50)
        let star = (0..<10).map { step in
            point(0.75 + CGFloat(step) / 10, step.isMultiple(of: 2) ? 17 : 6.8, from: centre)
        }
        context.addPath(polygon(star))
        context.fillPath()
    }

    /// Draws one letter of the system's own Devanagari as large as the square allows.
    private static func syllable(_ letter: String, in context: CGContext) {
        let base = CTFontCreateUIFontForLanguage(.emphasizedSystem, 100, "hi" as CFString) ?? CTFontCreateWithName("Helvetica" as CFString, 100, nil)
        let font = CTFontCreateForString(base, letter as CFString, CFRange(location: 0, length: letter.utf16.count))
        var characters = Array(letter.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        guard CTFontGetGlyphsForCharacters(font, &characters, &glyphs, characters.count),
              let outline = CTFontCreatePathForGlyph(font, glyphs[0], nil) else { return }
        let bounds = outline.boundingBoxOfPath
        guard bounds.width > 0, bounds.height > 0 else { return }
        let scale = 86 / max(bounds.width, bounds.height)
        context.translateBy(x: 50, y: 50)
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -bounds.midX, y: -bounds.midY)
        context.addPath(outline)
        context.fillPath()
    }

    private static func dharmaWheel(in context: CGContext) {
        context.setLineWidth(7)
        context.strokeEllipse(in: circle(middle, 34))
        context.fillEllipse(in: circle(middle, 10))
        for spoke in 0..<8 {
            let turn = CGFloat(spoke) / 8
            line(point(turn, 10), point(turn, 34), 4.5, in: context)
            context.fillEllipse(in: circle(point(turn, 41), 5))
        }
    }

    /// The double-edged sword in its ring, between two single-edged ones that cross at the foot.
    private static func khanda(in context: CGContext) {
        context.setLineWidth(5.5)
        context.strokeEllipse(in: circle(CGPoint(x: 50, y: 46), 19))
        let blade = CGMutablePath()
        blade.move(to: CGPoint(x: 50, y: 5))
        blade.addQuadCurve(to: CGPoint(x: 55, y: 68), control: CGPoint(x: 60, y: 24))
        blade.addLine(to: CGPoint(x: 45, y: 68))
        blade.addQuadCurve(to: CGPoint(x: 50, y: 5), control: CGPoint(x: 40, y: 24))
        blade.closeSubpath()
        context.addPath(blade)
        context.fillPath()
        line(CGPoint(x: 41, y: 70), CGPoint(x: 59, y: 70), 5, in: context)
        line(CGPoint(x: 50, y: 70), CGPoint(x: 50, y: 88), 5, in: context)
        context.fillEllipse(in: circle(CGPoint(x: 50, y: 91), 4.5))
        for mirror in [1, -1] as [CGFloat] {
            let x = { (value: CGFloat) in 50 + (value - 50) * mirror }
            let sabre = CGMutablePath()
            sabre.move(to: CGPoint(x: x(25), y: 14))
            sabre.addCurve(to: CGPoint(x: x(60), y: 86), control1: CGPoint(x: x(4), y: 44), control2: CGPoint(x: x(22), y: 74))
            sabre.addCurve(to: CGPoint(x: x(25), y: 14), control1: CGPoint(x: x(34), y: 70), control2: CGPoint(x: x(19), y: 44))
            sabre.closeSubpath()
            context.addPath(sabre)
            context.fillPath()
            line(CGPoint(x: x(57), y: 84), CGPoint(x: x(66), y: 88), 4.5, in: context)
        }
    }

    private static func ankh(in context: CGContext) {
        let loop = CGMutablePath()
        loop.move(to: CGPoint(x: 50, y: 48))
        loop.addCurve(to: CGPoint(x: 50, y: 9), control1: CGPoint(x: 24, y: 28), control2: CGPoint(x: 29, y: 9))
        loop.addCurve(to: CGPoint(x: 50, y: 48), control1: CGPoint(x: 71, y: 9), control2: CGPoint(x: 76, y: 28))
        loop.closeSubpath()
        stroke(loop, 9, in: context)
        context.addPath(polygon([
            CGPoint(x: 45, y: 46), CGPoint(x: 55, y: 46), CGPoint(x: 58.5, y: 93), CGPoint(x: 41.5, y: 93),
        ]))
        context.addPath(polygon([
            CGPoint(x: 50, y: 47), CGPoint(x: 80, y: 43.5), CGPoint(x: 80, y: 59.5), CGPoint(x: 50, y: 56),
            CGPoint(x: 20, y: 59.5), CGPoint(x: 20, y: 43.5),
        ]))
        context.fillPath(using: .winding)
    }

    private static func skull(in context: CGContext) {
        let bone = CGMutablePath()
        bone.move(to: CGPoint(x: 32, y: 70))
        bone.addCurve(to: CGPoint(x: 50, y: 9), control1: CGPoint(x: 2, y: 56), control2: CGPoint(x: 10, y: 9))
        bone.addCurve(to: CGPoint(x: 68, y: 70), control1: CGPoint(x: 90, y: 9), control2: CGPoint(x: 98, y: 56))
        bone.addLine(to: CGPoint(x: 68, y: 84))
        bone.addQuadCurve(to: CGPoint(x: 61, y: 91), control: CGPoint(x: 68, y: 91))
        bone.addLine(to: CGPoint(x: 39, y: 91))
        bone.addQuadCurve(to: CGPoint(x: 32, y: 84), control: CGPoint(x: 32, y: 91))
        bone.closeSubpath()
        let hollows = CGMutablePath()
        hollows.addEllipse(in: circle(CGPoint(x: 34, y: 46), 10.5))
        hollows.addEllipse(in: circle(CGPoint(x: 66, y: 46), 10.5))
        hollows.addPath(polygon([CGPoint(x: 50, y: 55), CGPoint(x: 56, y: 66), CGPoint(x: 44, y: 66)]))
        for tooth in [41, 50, 59] as [CGFloat] {
            hollows.addRect(CGRect(x: tooth - 1.8, y: 75, width: 3.6, height: 17))
        }
        context.addPath(bone.subtracting(hollows))
        context.fillPath()
    }

    private static func toriiGate(in context: CGContext) {
        let roof = CGMutablePath()
        roof.move(to: CGPoint(x: 5, y: 14))
        roof.addQuadCurve(to: CGPoint(x: 95, y: 14), control: CGPoint(x: 50, y: 24))
        roof.addLine(to: CGPoint(x: 91, y: 29))
        roof.addQuadCurve(to: CGPoint(x: 9, y: 29), control: CGPoint(x: 50, y: 36))
        roof.closeSubpath()
        context.addPath(roof)
        context.fillPath()
        context.fill([CGRect(x: 14, y: 43, width: 72, height: 8), CGRect(x: 46, y: 30, width: 8, height: 15)])
        context.addPath(polygon([CGPoint(x: 25, y: 31), CGPoint(x: 34, y: 31), CGPoint(x: 31, y: 91), CGPoint(x: 20, y: 91)]))
        context.addPath(polygon([CGPoint(x: 66, y: 31), CGPoint(x: 75, y: 31), CGPoint(x: 80, y: 91), CGPoint(x: 69, y: 91)]))
        context.fillPath(using: .winding)
    }

    /// The two halves with the eye of each in the other, the dark half left open so the ground shows through it.
    private static func yinYang(in context: CGContext) {
        let radius: CGFloat = 40
        let half = CGMutablePath()
        half.addArc(center: middle, radius: radius, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
        half.addArc(center: CGPoint(x: 50, y: 50 + radius / 2), radius: radius / 2, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: false)
        half.addArc(center: CGPoint(x: 50, y: 50 - radius / 2), radius: radius / 2, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: true)
        half.closeSubpath()
        let brightEye = CGPath(ellipseIn: circle(CGPoint(x: 50, y: 50 - radius / 2), 6.5), transform: nil)
        let darkEye = CGPath(ellipseIn: circle(CGPoint(x: 50, y: 50 + radius / 2), 6.5), transform: nil)
        context.addPath(half.union(brightEye).subtracting(darkEye))
        context.fillPath()
        context.setLineWidth(5)
        context.strokeEllipse(in: circle(middle, radius))
    }

    /// The waxing, the full and the waning moon.
    private static func tripleGoddess(in context: CGContext) {
        context.setLineWidth(6)
        context.strokeEllipse(in: circle(middle, 16))
        for mirror in [1, -1] as [CGFloat] {
            let moon = CGPath(ellipseIn: circle(CGPoint(x: 50 - 41 * mirror, y: 50), 23), transform: nil)
            let shadow = CGPath(ellipseIn: circle(CGPoint(x: 50 - 52 * mirror, y: 50), 23), transform: nil)
            context.addPath(moon.subtracting(shadow))
        }
        context.fillPath()
    }

    private static func ninePointedStar(in context: CGContext) {
        for offset in 0..<3 {
            stroke(polygon((0..<3).map { point(CGFloat(offset) / 9 + CGFloat($0) / 3, 42) }), 5.5, in: context)
        }
    }

    /// The folding fan of the Teodori, open, its ribs showing.
    private static func sacredFan(in context: CGContext) {
        let pivot = CGPoint(x: 50, y: 82)
        let reach: CGFloat = 56
        let span: CGFloat = 0.158
        let leaf = CGMutablePath()
        leaf.addLines(between: [point(-span, 23, from: pivot), point(-span, reach, from: pivot)])
        for step in 1...24 {
            leaf.addLine(to: point(-span + span * 2 * CGFloat(step) / 24, reach, from: pivot))
        }
        leaf.addLine(to: point(span, 23, from: pivot))
        for step in 1..<24 {
            leaf.addLine(to: point(span - span * 2 * CGFloat(step) / 24, 23, from: pivot))
        }
        leaf.closeSubpath()
        let creases = CGMutablePath()
        for rib in 1..<6 {
            let turn = -span + span * 2 * CGFloat(rib) / 6
            creases.addPath(polygon([
                point(turn - 0.0035, 21, from: pivot), point(turn - 0.0035, reach + 4, from: pivot),
                point(turn + 0.0035, reach + 4, from: pivot), point(turn + 0.0035, 21, from: pivot),
            ]))
        }
        context.addPath(leaf.subtracting(creases))
        context.fillPath()
        for rib in 0...6 {
            let turn = -span + span * 2 * CGFloat(rib) / 6
            line(pivot, point(turn, 22, from: pivot), 3, in: context)
        }
        context.fillEllipse(in: circle(pivot, 6))
    }

    private static func boomerang(in context: CGContext) {
        let wing = CGMutablePath()
        wing.move(to: CGPoint(x: 17, y: 82))
        wing.addCurve(to: CGPoint(x: 82, y: 17), control1: CGPoint(x: 18, y: 34), control2: CGPoint(x: 34, y: 18))
        stroke(wing, 21, in: context)
        context.saveGState()
        context.setBlendMode(.clear)
        for turn in [0.12, 0.31, 0.5, 0.69, 0.88] as [CGFloat] {
            let dot = bezier(turn, CGPoint(x: 17, y: 82), CGPoint(x: 18, y: 34), CGPoint(x: 34, y: 18), CGPoint(x: 82, y: 17))
            context.fillEllipse(in: circle(dot, 4))
        }
        context.restoreGState()
        for ring in [10, 19] as [CGFloat] {
            context.setLineWidth(4.5)
            context.strokeEllipse(in: circle(CGPoint(x: 72, y: 72), ring))
        }
    }

    private static func bezier(_ t: CGFloat, _ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint) -> CGPoint {
        let u = 1 - t
        let weights = [u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t]
        let points = [a, b, c, d]
        return CGPoint(
            x: zip(weights, points).reduce(0) { $0 + $1.0 * $1.1.x },
            y: zip(weights, points).reduce(0) { $0 + $1.0 * $1.1.y }
        )
    }

    /// Thor's hammer as it is worn, hanging from its ring.
    private static func mjolnir(in context: CGContext) {
        context.setLineWidth(6)
        context.strokeEllipse(in: circle(CGPoint(x: 50, y: 14), 8))
        context.fill(CGRect(x: 43, y: 22, width: 14, height: 38))
        let head = CGMutablePath()
        head.move(to: CGPoint(x: 38, y: 52))
        head.addLine(to: CGPoint(x: 62, y: 52))
        head.addLine(to: CGPoint(x: 92, y: 61))
        head.addLine(to: CGPoint(x: 87, y: 79))
        head.addLine(to: CGPoint(x: 62, y: 80))
        head.addLine(to: CGPoint(x: 50, y: 94))
        head.addLine(to: CGPoint(x: 38, y: 80))
        head.addLine(to: CGPoint(x: 13, y: 79))
        head.addLine(to: CGPoint(x: 8, y: 61))
        head.closeSubpath()
        let knot = CGMutablePath()
        knot.addEllipse(in: circle(CGPoint(x: 50, y: 69), 6.5))
        context.addPath(head.subtracting(knot))
        context.fillPath()
    }

    private static func dreamcatcher(in context: CGContext) {
        let centre = CGPoint(x: 50, y: 34)
        context.setLineWidth(5.5)
        context.strokeEllipse(in: circle(centre, 28))
        let web = polygon((0..<8).map { point(CGFloat($0) * 3 / 8, 26, from: centre) })
        stroke(web, 2.8, in: context)
        context.fillEllipse(in: circle(centre, 4.5))
        for (x, top, length) in [(28, 54, 26), (50, 63, 32), (72, 54, 26)] as [(CGFloat, CGFloat, CGFloat)] {
            line(CGPoint(x: x, y: top), CGPoint(x: x, y: top + 8), 3, in: context)
            let feather = CGMutablePath()
            feather.move(to: CGPoint(x: x, y: top + 5))
            feather.addQuadCurve(to: CGPoint(x: x, y: top + length), control: CGPoint(x: x + 12, y: top + length * 0.6))
            feather.addQuadCurve(to: CGPoint(x: x, y: top + 5), control: CGPoint(x: x - 12, y: top + length * 0.6))
            feather.closeSubpath()
            context.addPath(feather)
            context.fillPath()
        }
    }

    private static func flowerOfLife(in context: CGContext) {
        context.setLineWidth(4)
        context.strokeEllipse(in: circle(middle, 20))
        for petal in 0..<6 {
            context.strokeEllipse(in: circle(point(CGFloat(petal) / 6, 20), 20))
        }
        context.setLineWidth(5)
        context.strokeEllipse(in: circle(middle, 43))
    }

    private static func sealOfTheosophy(in context: CGContext) {
        hexagram(in: context, radius: 31, width: 5)
        context.setLineWidth(6)
        context.strokeEllipse(in: circle(middle, 41))
        context.fillEllipse(in: circle(middle, 7))
    }

    private static func scales(in context: CGContext) {
        line(CGPoint(x: 50, y: 14), CGPoint(x: 50, y: 84), 6, in: context)
        line(CGPoint(x: 30, y: 88), CGPoint(x: 70, y: 88), 7, in: context)
        context.fillEllipse(in: circle(CGPoint(x: 50, y: 12), 6))
        let beam = CGMutablePath()
        beam.move(to: CGPoint(x: 17, y: 27))
        beam.addQuadCurve(to: CGPoint(x: 83, y: 27), control: CGPoint(x: 50, y: 17))
        stroke(beam, 6, in: context)
        for x in [21, 79] as [CGFloat] {
            line(CGPoint(x: x, y: 27), CGPoint(x: x - 13, y: 58), 3, in: context)
            line(CGPoint(x: x, y: 27), CGPoint(x: x + 13, y: 58), 3, in: context)
            let pan = CGMutablePath()
            pan.move(to: CGPoint(x: x - 17, y: 58))
            pan.addLine(to: CGPoint(x: x + 17, y: 58))
            pan.addQuadCurve(to: CGPoint(x: x - 17, y: 58), control: CGPoint(x: x, y: 82))
            pan.closeSubpath()
            context.addPath(pan)
            context.fillPath()
        }
    }

    private static func feather(in context: CGContext) {
        let vane = CGMutablePath()
        vane.move(to: CGPoint(x: 86, y: 8))
        vane.addCurve(to: CGPoint(x: 30, y: 80), control1: CGPoint(x: 92, y: 46), control2: CGPoint(x: 70, y: 78))
        vane.addCurve(to: CGPoint(x: 86, y: 8), control1: CGPoint(x: 16, y: 48), control2: CGPoint(x: 44, y: 14))
        vane.closeSubpath()
        let cuts = CGMutablePath()
        let shaft = CGMutablePath()
        shaft.move(to: CGPoint(x: 26, y: 84))
        shaft.addQuadCurve(to: CGPoint(x: 72, y: 24), control: CGPoint(x: 42, y: 48))
        cuts.addPath(shaft.copy(strokingWithWidth: 4, lineCap: .round, lineJoin: .round, miterLimit: 10))
        cuts.addPath(polygon([CGPoint(x: 52, y: 52), CGPoint(x: 84, y: 48), CGPoint(x: 80, y: 57)]))
        cuts.addPath(polygon([CGPoint(x: 46, y: 50), CGPoint(x: 34, y: 28), CGPoint(x: 26, y: 38)]))
        context.addPath(vane.subtracting(cuts))
        context.fillPath()
        line(CGPoint(x: 27, y: 82), CGPoint(x: 15, y: 94), 5, in: context)
    }

    private static func lantern(in context: CGContext) {
        let handle = CGMutablePath()
        handle.move(to: CGPoint(x: 34, y: 27))
        handle.addCurve(to: CGPoint(x: 66, y: 27), control1: CGPoint(x: 32, y: 0), control2: CGPoint(x: 68, y: 0))
        stroke(handle, 5, in: context)
        let roof = CGMutablePath()
        roof.addPath(polygon([CGPoint(x: 38, y: 22), CGPoint(x: 62, y: 22), CGPoint(x: 74, y: 36), CGPoint(x: 26, y: 36)]))
        roof.addRoundedRect(in: CGRect(x: 24, y: 82, width: 52, height: 10), cornerWidth: 4, cornerHeight: 4)
        context.addPath(roof)
        context.fillPath()
        line(CGPoint(x: 31, y: 38), CGPoint(x: 31, y: 82), 5, in: context)
        line(CGPoint(x: 69, y: 38), CGPoint(x: 69, y: 82), 5, in: context)
        let flame = CGMutablePath()
        flame.move(to: CGPoint(x: 51, y: 42))
        flame.addCurve(to: CGPoint(x: 50, y: 78), control1: CGPoint(x: 70, y: 60), control2: CGPoint(x: 64, y: 78))
        flame.addCurve(to: CGPoint(x: 51, y: 42), control1: CGPoint(x: 34, y: 78), control2: CGPoint(x: 36, y: 60))
        flame.closeSubpath()
        context.addPath(flame)
        context.fillPath()
    }
}
