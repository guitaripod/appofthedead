import UIKit

/// How far something is come, as a rounded bar on its track. It draws nothing: two plain layers change colour and width,
/// where `UIProgressView` renders its pictures anew for every tint, which a grid of traditions asks for in every cell.
final class ThinProgressBar: UIView {
    private let fill = UIView()

    var progress: CGFloat = 0 {
        didSet { if progress != oldValue { setNeedsLayout() } }
    }

    var fillColor: UIColor? {
        get { fill.backgroundColor }
        set { fill.backgroundColor = newValue }
    }

    init(track: UIColor) {
        super.init(frame: .zero)
        backgroundColor = track
        clipsToBounds = true
        isUserInteractionEnabled = false
        addSubview(fill)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width * min(max(progress, 0), 1)
        let isMirrored = effectiveUserInterfaceLayoutDirection == .rightToLeft
        fill.frame = CGRect(x: isMirrored ? bounds.width - width : 0, y: 0, width: width, height: bounds.height)
        layer.cornerRadius = bounds.height / 2
        fill.layer.cornerRadius = bounds.height / 2
    }
}
