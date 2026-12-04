import MidgarStage
import UIKit

extension PaywallViewController: UIScrollViewDelegate {
    /// Puts the hero at the head of `header`, lets its light reach the screen's edges and hangs the person's cards
    /// on it once they are drawn.
    func raiseHero(in header: UIStackView, reason: PaywallReason, journey: PaywallJourney) {
        guard heroView.isRunning else { return }
        heroView.bleed = PaywallStage.bleed
        header.insertArrangedSubview(heroView, at: 0)
        header.setCustomSpacing(PaywallStage.gap, after: heroView)
        let height = heroView.heightAnchor.constraint(equalToConstant: PaywallStage.height(in: view.bounds.height) ?? 0)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        heroHeight = height
        Task { [weak self] in
            let cards = await PaywallStage.cards(reason: reason, journey: journey)
            self?.heroView.show(cards)
        }
    }

    /// Sizes the hero for the paywall's height. Where it stands, the scrolling content starts under the status bar,
    /// beside the close button, in place of under it; where it does not, the paywall is laid out as it was.
    func fitHero() {
        guard let heroHeight, let heroRoom else { return }
        let height = PaywallStage.height(in: view.bounds.height)
        if let height, heroHeight.constant != height { heroHeight.constant = height }
        guard heroView.isHidden != (height == nil) || heroRoom.raised.isActive != (height != nil) else { return }
        heroView.isHidden = height == nil
        heroView.isOutOfSight = height == nil
        NSLayoutConstraint.deactivate([height == nil ? heroRoom.raised : heroRoom.underCloseButton])
        NSLayoutConstraint.activate([height == nil ? heroRoom.underCloseButton : heroRoom.raised])
        heroRoom.contentTop.constant = height == nil ? PapyrusDesignSystem.Spacing.small : PaywallStage.topMargin
    }

    /// Celebrates on the hero, brought back into sight, and calls `finish` once the celebration has been watched.
    /// Nothing can be tapped or swiped away meanwhile, so the purchase is finished exactly once.
    func celebrateOnHero(in scrollView: UIScrollView, then finish: @escaping () -> Void) {
        guard heroView.isRunning, !heroView.isHidden, let watched = MidgarHeroView.celebrationWorthWatching else {
            finish()
            return
        }
        view.isUserInteractionEnabled = false
        isModalInPresentation = true
        scrollView.setContentOffset(CGPoint(x: 0, y: -scrollView.adjustedContentInset.top), animated: true)
        heroView.isOutOfSight = false
        heroView.celebrate()
        Task { [weak self] in
            try? await Task.sleep(for: watched)
            self?.view.isUserInteractionEnabled = true
            finish()
        }
    }

    /// The hero draws nothing once it has scrolled out of the scroll view.
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !heroView.isHidden else { return }
        let frame = heroView.convert(heroView.bounds, to: scrollView)
        heroView.isOutOfSight = frame.maxY + heroView.bleed.bottom < scrollView.bounds.minY
    }
}

/// The constraints that make room for the hero: the scroll view's top under the close button or raised to the top of
/// the screen, where its content still starts under the status bar and the hero's light rises behind it, and the
/// content's top inside it.
struct PaywallHeroRoom {
    let underCloseButton: NSLayoutConstraint
    let raised: NSLayoutConstraint
    let contentTop: NSLayoutConstraint
}
