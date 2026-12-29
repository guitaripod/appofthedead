import MidgarCore
import MidgarUI
import UIKit

/// A deity to put a question to: its mark in its colour, its name, what it rules and the tradition it belongs to. It
/// places its views itself, since a whole row of these is made within one frame of a scroll.
final class DeityCell: UICollectionViewCell {
    private static let medallionSide: CGFloat = 64
    private static let markSide: CGFloat = 40
    private static let cornerRadius: CGFloat = 20

    private let card = UIView()
    private let medallion = DeityMedallionView(side: medallionSide)
    private let mark = UIImageView()
    private let nameLabel = UILabel()
    private let roleLabel = UILabel()
    private let traditionLabel = UILabel()
    private let check = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        card.layer.cornerRadius = Self.cornerRadius
        card.layer.shadowOffset = CGSize(width: 0, height: 4)
        mark.contentMode = .scaleAspectFit
        mark.tintColor = .white
        nameLabel.font = .systemFont(ofSize: 16, weight: .bold)
        nameLabel.textColor = UIColor.Papyrus.primaryText
        nameLabel.numberOfLines = 2
        nameLabel.adjustsFontSizeToFitWidth = true
        nameLabel.minimumScaleFactor = 0.8
        roleLabel.font = .systemFont(ofSize: 12, weight: .medium)
        roleLabel.textColor = UIColor.Papyrus.secondaryText
        roleLabel.numberOfLines = 2
        traditionLabel.font = .systemFont(ofSize: 11, weight: .medium)
        check.tintColor = UIColor.Papyrus.gold
        check.contentMode = .scaleAspectFit
        contentView.addSubview(card)
        medallion.addSubview(mark)
        for label in [nameLabel, roleLabel, traditionLabel] { label.textAlignment = .center }
        for view in [medallion, nameLabel, roleLabel, traditionLabel] { card.addSubview(view) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isHighlighted: Bool {
        didSet { contentView.midgarShowsPress(isHighlighted) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        card.frame = contentView.bounds
        card.layer.shadowPath = UIBezierPath(roundedRect: card.bounds, cornerRadius: Self.cornerRadius).cgPath
        let size = card.bounds.size
        let words = CGSize(width: size.width - 16, height: .greatestFiniteMagnitude)
        let heights = [nameLabel, roleLabel, traditionLabel].map { $0.sizeThatFits(words).height.rounded(.up) }
        let total = Self.medallionSide + 8 + heights.reduce(0, +) + 8
        var y = max(12, ((size.height - total) / 2).rounded())
        medallion.bounds = CGRect(x: 0, y: 0, width: Self.medallionSide, height: Self.medallionSide)
        medallion.center = CGPoint(x: size.width / 2, y: y + Self.medallionSide / 2)
        mark.frame = medallion.bounds.insetBy(dx: (Self.medallionSide - Self.markSide) / 2, dy: (Self.medallionSide - Self.markSide) / 2)
        y += Self.medallionSide + 8
        for (label, height) in zip([nameLabel, roleLabel, traditionLabel], heights) {
            label.frame = CGRect(x: 8, y: y, width: words.width, height: height)
            y += height + 4
        }
        let isMirrored = effectiveUserInterfaceLayoutDirection == .rightToLeft
        check.frame = CGRect(x: isMirrored ? 8 : size.width - 32, y: 8, width: 24, height: 24)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        medallion.layer.removeAllAnimations()
    }

    func configure(with deity: OracleViewModel.Deity, isSelected: Bool) {
        let color = PapyrusDesignSystem.Colors.tradition(deity.color)
        nameLabel.text = deity.name
        roleLabel.text = deity.role
        traditionLabel.text = deity.tradition.uppercased()
        traditionLabel.textColor = color.withAlphaComponent(0.8)
        mark.image = IconProvider.emblem(deity.avatar, pointSize: 28)
        medallion.light(color)
        card.backgroundColor = isSelected ? UIColor.Papyrus.cardBackground.withAlphaComponent(0.95) : UIColor.Papyrus.cardBackground
        card.layer.borderColor = (isSelected ? UIColor.Papyrus.gold : UIColor.Papyrus.aged.withAlphaComponent(0.3)).cgColor
        card.layer.borderWidth = isSelected ? 2 : 1
        card.layer.shadowColor = (isSelected ? UIColor.Papyrus.gold : .black).cgColor
        card.layer.shadowOpacity = isSelected ? 0.3 : 0.1
        card.layer.shadowRadius = isSelected ? 12 : 8
        showChoice(isSelected)
        setNeedsLayout()
    }

    /// The deity chosen now carries a check, and its mark floats.
    private func showChoice(_ isSelected: Bool) {
        check.isHidden = !isSelected
        medallion.layer.removeAllAnimations()
        guard isSelected else { return }
        if check.image == nil {
            check.image = UIImage(systemName: "checkmark.circle.fill")
            card.addSubview(check)
        }
        let float = CABasicAnimation(keyPath: "transform.translation.y")
        float.preferredFrameRateRange = MidgarFrameRate.drift.range()
        float.fromValue = -3
        float.toValue = 3
        float.duration = 2
        float.autoreverses = true
        float.repeatCount = .infinity
        float.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        float.isRemovedOnCompletion = false
        medallion.layer.add(float, forKey: "floating")
    }
}
