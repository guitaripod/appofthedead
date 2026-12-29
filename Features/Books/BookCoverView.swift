import AppOfTheDeadCore
import MidgarCore
import UIKit

/// A book's cover standing on the shelf: `NightPlate`'s binding in the tradition's colour, drawn once off the main thread
/// and kept, with a lock at its corner while the book is not open to this person.
final class BookCoverView: UIView {
    private let picture = UIImageView()
    private var lock: UIImageView?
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
        addSubview(picture)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        picture.frame = bounds
        let isMirrored = effectiveUserInterfaceLayoutDirection == .rightToLeft
        lock?.frame = CGRect(x: isMirrored ? 6 : bounds.width - 30, y: 6, width: 24, height: 24)
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 6).cgPath
    }

    func show(_ tradition: BeliefSystem?, isUnlocked: Bool) {
        showLock(!isUnlocked)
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

    private func showLock(_ isLocked: Bool) {
        lock?.isHidden = !isLocked
        guard isLocked, lock == nil else { return }
        let mark = UIImageView(image: UIImage(
            systemName: "lock.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .bold)))
        mark.tintColor = PapyrusDesignSystem.Colors.Core.parchment
        mark.contentMode = .center
        mark.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        mark.layer.cornerRadius = 12
        addSubview(mark)
        lock = mark
    }

    @concurrent
    private static func bind(_ subject: NightPlate.Subject) async -> UIImage? {
        NightPlate.cover(subject, titled: true).preparingThumbnail(of: pixels)
    }
}
