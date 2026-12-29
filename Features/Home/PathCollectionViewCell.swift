import MidgarUI
import UIKit

/// A tradition on Home's grid: its mark, its name and how far it is walked. It places its few views itself and builds a
/// badge only once a path wears one, since a row of these is made within a single frame of the first scroll.
final class PathCollectionViewCell: UICollectionViewCell {
    /// The height every card of a row stands at: the picture and the bar as they are, the words at the text size now set.
    static func height(isTablet: Bool, traits: UITraitCollection) -> CGFloat {
        let base: CGFloat = isTablet ? 204 : 182
        return UIFontMetrics(forTextStyle: .footnote).scaledValue(for: base - fixedHeight, compatibleWith: traits) + fixedHeight
    }

    private static let fixedHeight: CGFloat = 116
    private static let wellSide: CGFloat = 60
    private static let iconSide: CGFloat = 30
    private static let barHeight: CGFloat = 6

    private let card = UIView()
    private let iconWell = UIView()
    private let iconImageView = UIImageView()
    private let nameLabel = UILabel()
    private let progressView = ThinProgressBar(track: PapyrusDesignSystem.Colors.Component.Progress.track)
    private let xpLabel = UILabel()
    private var lockBadge: PathBadgeView?
    private var statusBadge: PathBadgeView?
    private var mistakeBadge: PathBadgeView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        card.layer.cornerRadius = PapyrusDesignSystem.CornerRadius.large
        card.layer.cornerCurve = .continuous
        card.layer.borderWidth = 1
        card.backgroundColor = PapyrusDesignSystem.Colors.Core.surface.withAlphaComponent(0.88)
        card.midgarLiftsOnHover(cornerRadius: PapyrusDesignSystem.CornerRadius.large)
        iconWell.layer.cornerRadius = Self.wellSide / 2
        iconImageView.contentMode = .scaleAspectFit
        nameLabel.font = PapyrusDesignSystem.Typography.serif(16, weight: .semibold)
        nameLabel.numberOfLines = 2
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.adjustsFontSizeToFitWidth = true
        nameLabel.minimumScaleFactor = 0.75
        xpLabel.font = PapyrusDesignSystem.Typography.rounded(12, weight: .medium, textStyle: .caption1)
        xpLabel.textColor = UIColor.Papyrus.secondaryText
        for label in [nameLabel, xpLabel] {
            label.adjustsFontForContentSizeCategory = true
            label.textAlignment = .center
        }
        contentView.addSubview(card)
        for view in [iconWell, nameLabel, progressView, xpLabel] { card.addSubview(view) }
        iconWell.addSubview(iconImageView)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isHighlighted: Bool {
        didSet { contentView.midgarShowsPress(isHighlighted) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        card.frame = contentView.bounds
        let size = card.bounds.size
        let words = CGSize(width: size.width - 16, height: .greatestFiniteMagnitude)
        let numbers = xpLabel.sizeThatFits(words).height
        let fixed = Self.wellSide + 8 + 10 + Self.barHeight + 4 + numbers
        let name = min(nameLabel.sizeThatFits(words).height, max(nameLabel.font.lineHeight, size.height - 16 - fixed)).rounded(.up)
        var y = max(8, ((size.height - fixed - name) / 2).rounded())
        iconWell.frame = CGRect(x: ((size.width - Self.wellSide) / 2).rounded(), y: y, width: Self.wellSide, height: Self.wellSide)
        iconImageView.frame = iconWell.bounds.insetBy(dx: (Self.wellSide - Self.iconSide) / 2, dy: (Self.wellSide - Self.iconSide) / 2)
        y += Self.wellSide + 8
        nameLabel.frame = CGRect(x: 8, y: y, width: words.width, height: name)
        y += name + 10
        progressView.frame = CGRect(x: 16, y: y, width: size.width - 32, height: Self.barHeight)
        y += Self.barHeight + 4
        xpLabel.frame = CGRect(x: 8, y: y, width: words.width, height: numbers)
        placeBadges(in: size)
    }

    /// What the path is stands at the trailing corner, what it asks for at the leading one.
    private func placeBadges(in size: CGSize) {
        let isMirrored = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let place = { (badge: PathBadgeView?, side: CGFloat, inset: CGFloat, isTrailing: Bool) in
            guard let badge else { return }
            let width = max(side, badge.contentWidth)
            let x = isTrailing != isMirrored ? size.width - inset - width : inset
            badge.frame = CGRect(x: x, y: inset, width: width, height: side)
        }
        place(lockBadge, 26, 10, true)
        place(statusBadge, 24, 8, true)
        place(mistakeBadge, 20, 8, false)
    }

    func configure(with item: PathItem) {
        iconImageView.image = IconProvider.emblem(item.icon, pointSize: 28)
        iconImageView.tintColor = item.color
        iconImageView.alpha = item.isUnlocked ? 1 : 0.55
        iconWell.backgroundColor = item.color.withAlphaComponent(item.isUnlocked ? 0.16 : 0.08)
        card.layer.borderColor = (item.isUnlocked ? item.color.withAlphaComponent(0.35) : UIColor.white.withAlphaComponent(0.08)).cgColor
        nameLabel.text = item.name
        nameLabel.textColor = item.isUnlocked ? PapyrusDesignSystem.Colors.Dynamic.primaryText : PapyrusDesignSystem.Colors.Dynamic.secondaryText
        progressView.fillColor = item.isUnlocked ? item.color : item.color.withAlphaComponent(0.5)
        progressView.progress = CGFloat(item.progress)
        xpLabel.text = String(localized: "\(item.currentXP) / \(item.totalXP) XP")
        accessibilityLabel = item.isUnlocked
            ? String(localized: "\(item.name), \(item.currentXP) of \(item.totalXP) XP")
            : String(localized: "\(item.name), locked")
        showLock(!item.isUnlocked)
        showStatus(of: item)
        showMistakes(item.isUnlocked ? item.mistakeCount : 0)
        setNeedsLayout()
    }

    private func showLock(_ isLocked: Bool) {
        lockBadge?.isHidden = !isLocked
        guard isLocked, lockBadge == nil else { return }
        let badge = PathBadgeView(ground: PapyrusDesignSystem.Colors.Core.surfaceRaised)
        badge.showSymbol("lock.fill", pointSize: 11, tint: PapyrusDesignSystem.Colors.Dynamic.secondaryText)
        card.addSubview(badge)
        lockBadge = badge
    }

    private func showStatus(of item: PathItem) {
        let symbol: String?
        switch item.status {
        case .completed: symbol = "checkmark"
        case .mastered: symbol = "crown.fill"
        default: symbol = nil
        }
        statusBadge?.isHidden = symbol == nil
        guard let symbol else { return }
        let badge = statusBadge ?? PathBadgeView(ground: item.color)
        badge.backgroundColor = item.status == .mastered ? PapyrusDesignSystem.Colors.Core.goldLeaf : item.color
        badge.showSymbol(symbol, pointSize: 12, tint: PapyrusDesignSystem.Colors.Core.ink)
        guard statusBadge == nil else { return }
        card.addSubview(badge)
        statusBadge = badge
    }

    private func showMistakes(_ count: Int) {
        mistakeBadge?.isHidden = count == 0
        guard count > 0 else { return }
        let badge = mistakeBadge ?? PathBadgeView(ground: PapyrusDesignSystem.Colors.Core.tombRed)
        badge.showText("\(count)")
        guard mistakeBadge == nil else { return }
        card.addSubview(badge)
        mistakeBadge = badge
    }
}

/// A small round badge at a card's corner, with a symbol or a number in it.
final class PathBadgeView: UIView {
    private let symbol = UIImageView()
    private var label: UILabel?

    init(ground: UIColor) {
        super.init(frame: .zero)
        backgroundColor = ground
        symbol.contentMode = .center
        addSubview(symbol)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// The width its number needs, nothing for a symbol.
    var contentWidth: CGFloat { label.map { ($0.intrinsicContentSize.width + 8).rounded(.up) } ?? 0 }

    func showSymbol(_ name: String, pointSize: CGFloat, tint: UIColor) {
        symbol.image = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize, weight: .bold))
        symbol.tintColor = tint
    }

    func showText(_ text: String) {
        let label = self.label ?? UILabel()
        label.text = text
        guard self.label == nil else { return }
        label.font = PapyrusDesignSystem.Typography.rounded(12, weight: .bold, textStyle: .caption1)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .white
        label.textAlignment = .center
        addSubview(label)
        self.label = label
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
        symbol.frame = bounds
        label?.frame = bounds
    }
}
