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
        for view in [cover, statusLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(view)
        }
        NSLayoutConstraint.activate([
            cover.topAnchor.constraint(equalTo: contentView.topAnchor),
            cover.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            statusLabel.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: Self.gap),
            statusLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            statusLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            statusLabel.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isHighlighted: Bool {
        didSet { contentView.midgarShowsPress(isHighlighted) }
    }

    func configure(with book: Book, progress: BookProgress?, beliefSystem: BeliefSystem?, isUnlocked: Bool) {
        cover.show(beliefSystem, isUnlocked: isUnlocked)
        let isFinished = isUnlocked && progress?.isCompleted == true
        statusLabel.text = BookStatus.text(for: book, progress: progress, isUnlocked: isUnlocked)
        statusLabel.textColor = isFinished ? PapyrusDesignSystem.Colors.goldLeaf : PapyrusDesignSystem.Colors.secondaryText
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
