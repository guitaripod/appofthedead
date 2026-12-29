import AppOfTheDeadCore
import MidgarUI
import UIKit

/// A book on a card of its own: its cover, its title, and how far it is read. The books being read always stand on one,
/// and every book does in the list layout.
final class BookListCell: UICollectionViewCell {
    static let height: CGFloat = 132

    private let card = DashboardCardView()
    private let cover = BookCoverView()
    private let titleLabel = UILabel()
    private let statusLabel = UILabel()
    private let progressView = UIProgressView(progressViewStyle: .default)
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.forward"))

    override init(frame: CGRect) {
        super.init(frame: frame)
        titleLabel.font = PapyrusDesignSystem.Typography.serif(17, weight: .semibold, textStyle: .headline)
        titleLabel.numberOfLines = 0
        statusLabel.font = PapyrusDesignSystem.Typography.sans(13, weight: .medium, textStyle: .footnote)
        for label in [titleLabel, statusLabel] { label.adjustsFontForContentSizeCategory = true }
        progressView.trackTintColor = PapyrusDesignSystem.Colors.Component.Progress.track
        progressView.layer.cornerRadius = 2
        progressView.clipsToBounds = true
        chevron.tintColor = PapyrusDesignSystem.Colors.tertiaryText
        chevron.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)
        let text = UIStackView(arrangedSubviews: [titleLabel, progressView, statusLabel])
        text.axis = .vertical
        text.spacing = 8
        let row = UIStackView(arrangedSubviews: [cover, text, chevron])
        row.alignment = .center
        row.spacing = 16
        for view in [card, row] as [UIView] { view.translatesAutoresizingMaskIntoConstraints = false }
        contentView.addSubview(card)
        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            row.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: 14),
            row.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            cover.widthAnchor.constraint(equalToConstant: 68),
            progressView.heightAnchor.constraint(equalToConstant: 4),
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
        titleLabel.text = book.title
        titleLabel.textColor = isUnlocked ? PapyrusDesignSystem.Colors.primaryText : PapyrusDesignSystem.Colors.secondaryText
        let isFinished = isUnlocked && progress?.isCompleted == true
        statusLabel.text = BookStatus.text(for: book, progress: progress, isUnlocked: isUnlocked)
        statusLabel.textColor = isFinished ? PapyrusDesignSystem.Colors.goldLeaf : PapyrusDesignSystem.Colors.secondaryText
        progressView.isHidden = progress == nil || !isUnlocked || isFinished
        progressView.progress = Float(progress?.readingProgress ?? 0)
        progressView.progressTintColor = beliefSystem.map { PapyrusDesignSystem.Colors.tradition($0.color) } ?? PapyrusDesignSystem.Colors.goldLeaf
        accessibilityLabel = book.title
        accessibilityValue = statusLabel.text
    }
}
