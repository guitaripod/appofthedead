import UIKit

/// The marks the app shows: a tradition's own (`TraditionGlyph`) where SF Symbols has none for it, an SF Symbol for the
/// rest. Every image is a template, so whoever shows it decides its colour, and every call is safe off the main thread.
nonisolated enum IconProvider {

    /// How much taller than its point size an SF Symbol is drawn, so a glyph of the same point size stands as tall.
    private static let symbolGrowth: CGFloat = 1.12

    /// `NSCache` keeps its own lock, so every thread may ask it.
    nonisolated(unsafe) private static let glyphs = NSCache<NSString, UIImage>()

    /// The mark `name` stands for: a tradition's icon name from `aotd.json`, a `TraditionGlyph`, or an SF Symbol.
    static func mark(_ name: String, pointSize: CGFloat, weight: UIImage.SymbolWeight = .medium) -> UIImage? {
        if let glyph = TraditionGlyph(rawValue: name) {
            return image(of: glyph, side: (pointSize * symbolGrowth).rounded())
        }
        let configuration = UIImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        return UIImage(systemName: symbols[name] ?? name, withConfiguration: configuration)
    }

    /// The mark of a tradition or a deity, or sparkles for a name nothing draws.
    static func emblem(_ name: String, pointSize: CGFloat = 60, weight: UIImage.SymbolWeight = .medium) -> UIImage? {
        mark(name, pointSize: pointSize, weight: weight) ?? mark("sparkles", pointSize: pointSize, weight: weight)
    }

    /// The point sizes the lists draw their marks at: a trophy and a row, a card, a deity on a card, in a row and beside
    /// its words.
    private static let listSizes: [CGFloat] = [60, 28, 22, 12]
    private static let listSymbols = ["lock.fill", "checkmark", "crown.fill", "checkmark.circle.fill", "sparkles"]

    /// Draws every mark the lists show before one is scrolled to, off the main thread. What is already drawn costs a
    /// lookup, so it is asked for again each time the app comes back, when the system has emptied the cache.
    @concurrent
    static func warm() async {
        for size in listSizes {
            for glyph in TraditionGlyph.allCases { _ = mark(glyph.rawValue, pointSize: size) }
            for name in symbols.keys { _ = mark(name, pointSize: size)?.cgImage }
        }
        for name in listSymbols { _ = UIImage(systemName: name)?.cgImage }
    }

    /// Draws the marks `names` stand for at `pointSizes` off the main thread, for a list about to show them.
    @concurrent
    static func warm(_ names: [String], pointSizes: [CGFloat]) async {
        for name in Set(names) {
            for size in pointSizes { _ = mark(name, pointSize: size)?.cgImage }
        }
    }

    /// The traditions whose icon name in `aotd.json` an SF Symbol draws well.
    private static let symbols = [
        "owl": "building.columns.fill",
        "faravahar": "flame.fill",
        "living_water": "drop.fill",
        "eye": "eye.fill",
    ]

    private static func image(of glyph: TraditionGlyph, side: CGFloat) -> UIImage {
        let key = "\(glyph.rawValue)-\(side)" as NSString
        if let ready = glyphs.object(forKey: key) { return ready }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            UIColor.white.set()
            context.cgContext.scaleBy(x: side / TraditionGlyph.side, y: side / TraditionGlyph.side)
            glyph.draw(in: context.cgContext)
        }.withRenderingMode(.alwaysTemplate)
        glyphs.setObject(image, forKey: key)
        return image
    }
}
