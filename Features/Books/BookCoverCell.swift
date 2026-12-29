import AppOfTheDeadCore
import MidgarUI
import UIKit

/// A book on the Library's shelves: its cover, and how far it is read or what it takes to open it.
final class BookCoverCell: UICollectionViewCell {
    private let cover = BookCoverView()
    private let statusLabel = UILabel()
    private static let gap: CGFloat = 10

    /// The room a cover `width` points wide needs with its line under it, two of them at the accessibility text sizes.
    static func height(width: CGFloat, traits: UITraitCollection) -> CGFloat {
        let lines: CGFloat = traits.preferredContentSizeCategory.isAccessibilityCategory ? 2 : 1
        return (width * BookCoverView.aspect + gap + statusFont.lineHeight * lines).rounded(.up)
    }

    private static var statusFont: UIFont { PapyrusDesignSystem.Typography.sans(12, weight: .medium, textStyle: .caption1) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        statusLabel.font = Self.statusFont
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 2
        cover.midgarLiftsOnHover(cornerRadius: 6)
        contentView.addSubview(cover)
        contentView.addSubview(statusLabel)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = contentView.bounds.size
        cover.frame = CGRect(x: 0, y: 0, width: size.width, height: size.width * BookCoverView.aspect)
        let room = CGSize(width: size.width, height: max(0, size.height - cover.frame.maxY - Self.gap))
        let words = min(statusLabel.sizeThatFits(room).height, room.height)
        statusLabel.frame = CGRect(x: 0, y: cover.frame.maxY + Self.gap, width: size.width, height: words)
    }

    override var isHighlighted: Bool {
        didSet { contentView.midgarShowsPress(isHighlighted) }
    }

    func configure(with book: Book, progress: BookProgress?, beliefSystem: BeliefSystem?, isUnlocked: Bool) {
        cover.show(beliefSystem, isUnlocked: isUnlocked)
        let isFinished = isUnlocked && progress?.isCompleted == true
        statusLabel.text = BookStatus.text(for: book, progress: progress, isUnlocked: isUnlocked)
        statusLabel.textColor = isFinished ? PapyrusDesignSystem.Colors.goldLeaf : PapyrusDesignSystem.Colors.secondaryText
        setNeedsLayout()
        accessibilityLabel = book.title
        accessibilityValue = statusLabel.text
    }
}

/// What the Library says about a book: finished, how far it is read, how long it takes, or that it is locked.
enum BookStatus {
    static func text(for book: Book, progress: BookProgress?, isUnlocked: Bool) -> String {
        guard isUnlocked else { return String(localized: "Locked") }
        guard let progress else { return Duration.seconds(book.estimatedReadingTime * 60).formatted(readingTime) }
        guard !progress.isCompleted else { return String(localized: "Completed") }
        return String(localized: "\(Int(progress.readingProgress * 100))% Complete")
    }

    private static let readingTime = Duration.UnitsFormatStyle.units(allowed: [.hours, .minutes], width: .abbreviated)
}
