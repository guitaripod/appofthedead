import UIKit

/// The round ground a deity's mark stands on, lit from its upper corner in the deity's colour.
final class DeityMedallionView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }

    init(side: CGFloat) {
        super.init(frame: .zero)
        clipsToBounds = true
        layer.cornerRadius = side / 2
        let gradient = layer as? CAGradientLayer
        gradient?.startPoint = .zero
        gradient?.endPoint = CGPoint(x: 1, y: 1)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func light(_ color: UIColor) {
        backgroundColor = color
        (layer as? CAGradientLayer)?.colors = [color.withAlphaComponent(0.8).cgColor, color.cgColor]
    }
}
