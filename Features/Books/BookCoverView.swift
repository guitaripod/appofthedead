import AppOfTheDeadCore
import MidgarCore
import UIKit

/// A book's cover standing on the shelf: `NightPlate`'s binding in the tradition's colour, drawn once off the main thread
/// and kept, with a lock at its corner while the book is not open to this person.
final class BookCoverView: UIView {
    private let picture = UIImageView()
    private let lock = UIView()
    private var shownId: String?
    private var drawing: Task<Void, Never>?

    /// The covers drawn so far, each at the size of the largest place one stands in.
    private static let drawn: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 30
        return cache
    }()
    nonisolated private static let pixels = CGSize(width: 390, height: 585)
    static let aspect: CGFloat = 1.5

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = false
        picture.backgroundColor = PapyrusDesignSystem.Colors.Core.surfaceRaised
        picture.contentMode = .scaleAspectFill
        picture.clipsToBounds = true
        picture.layer.cornerRadius = 6
        picture.layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.55
        layer.shadowRadius = 9
        layer.shadowOffset = CGSize(width: 0, height: 6)
        let symbol = UIImageView(image: UIImage(
            systemName: "lock.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .bold)))
        symbol.tintColor = PapyrusDesignSystem.Colors.Core.parchment
        lock.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        lock.layer.cornerRadius = 12
        for view in [picture, lock, symbol] as [UIView] { view.translatesAutoresizingMaskIntoConstraints = false }
        addSubview(picture)
        addSubview(lock)
        lock.addSubview(symbol)
        NSLayoutConstraint.activate([
            picture.topAnchor.constraint(equalTo: topAnchor),
            picture.bottomAnchor.constraint(equalTo: bottomAnchor),
            picture.leadingAnchor.constraint(equalTo: leadingAnchor),
            picture.trailingAnchor.constraint(equalTo: trailingAnchor),
            lock.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            lock.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            lock.widthAnchor.constraint(equalToConstant: 24),
            lock.heightAnchor.constraint(equalToConstant: 24),
            symbol.centerXAnchor.constraint(equalTo: lock.centerXAnchor),
            symbol.centerYAnchor.constraint(equalTo: lock.centerYAnchor),
            heightAnchor.constraint(equalTo: widthAnchor, multiplier: Self.aspect),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 6).cgPath
    }

    func show(_ tradition: BeliefSystem?, isUnlocked: Bool) {
        lock.isHidden = isUnlocked
        picture.alpha = isUnlocked ? 1 : 0.5
        guard tradition?.id != shownId || picture.image == nil else { return }
        shownId = tradition?.id
        drawing?.cancel()
        guard let tradition else {
            picture.image = nil
            return
        }
        if let ready = Self.drawn.object(forKey: tradition.id as NSString) {
            picture.image = ready
            return
        }
        picture.image = nil
        let subject = NightPlate.Subject(
            mark: tradition.icon, name: tradition.name, color: PapyrusDesignSystem.Colors.tradition(tradition.color))
        drawing = Task { [weak self] in
            guard let cover = await Self.bind(subject) else { return }
            Self.drawn.setObject(cover, forKey: tradition.id as NSString)
            guard !Task.isCancelled, let self, shownId == tradition.id else { return }
            picture.image = cover
        }
    }

    @concurrent
    private static func bind(_ subject: NightPlate.Subject) async -> UIImage? {
        NightPlate.cover(subject, titled: true).preparingThumbnail(of: pixels)
    }
}
