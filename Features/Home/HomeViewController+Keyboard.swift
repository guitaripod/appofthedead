import UIKit

extension HomeViewController {
    override var keyCommands: [UIKeyCommand]? {
        guard AdaptiveLayoutManager.shared.isIPad else { return nil }
        return [
            UIKeyCommand(
                title: String(localized: "Refresh"),
                action: #selector(refreshData),
                input: "r",
                modifierFlags: .command
            ),
            UIKeyCommand(
                title: String(localized: "Open Path"),
                action: #selector(openFocusedPath),
                input: "\r",
                modifierFlags: []
            )
        ]
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(openFocusedPath) {
            return presentedViewController == nil && focusedPath != nil
        }
        return super.canPerformAction(action, withSender: sender)
    }

    @objc private func refreshData() {
        viewModel.loadData()
    }

    /// Return opens the path the keyboard's focus ring is on, exactly as a tap does; the arrow keys and Tab stay with
    /// the focus system, which is what moves that ring.
    @objc private func openFocusedPath() {
        guard presentedViewController == nil, let focusedPath else { return }
        collectionView(collectionView, didSelectItemAt: focusedPath)
    }

    private var focusedPath: IndexPath? {
        var candidate = UIFocusSystem.focusSystem(for: self)?.focusedItem as? UIView
        while let current = candidate {
            if let cell = current as? UICollectionViewCell, let indexPath = collectionView.indexPath(for: cell) {
                return indexPath
            }
            candidate = current.superview
        }
        return nil
    }
}
