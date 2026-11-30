import UIKit

/// The foot of an iPhone Duo's vertical bar, where the thumb already rests: a screen's own rooms and its one-press
/// actions as plain bar items.
///
/// The bar only exists while the window draws its bars down a side edge. Without one the same items would become a
/// horizontal strip under the screen, so the toolbar stays hidden there and nothing costs a row.
@MainActor
enum DuoSideBar {
    /// True while the window draws its bars down a side edge, which the outer display does in every orientation and the
    /// inner display does held sideways. A split view's list column keeps horizontal bars, so this is read per screen.
    static func isPresent(in traits: UITraitCollection?) -> Bool {
        #if canImport(UIKit, _version: 9127.0.85)
        guard #available(iOS 27.1, *), let traits else { return false }
        return traits.verticalBarEdge == .leading || traits.verticalBarEdge == .trailing
        #else
        return false
        #endif
    }

    /// Calls `changed` whenever a trait that can move the bars changes, so a fold, a rotation or a resize re-places
    /// the foot's items without a relaunch.
    static func observe<Controller: UIViewController>(
        _ controller: Controller,
        _ changed: @escaping @MainActor (Controller) -> Void
    ) {
        #if canImport(UIKit, _version: 9127.0.85)
        guard #available(iOS 27.1, *) else { return }
        controller.registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) {
            (observed: Controller, _: UITraitCollection) in
            MainActor.assumeIsolated { changed(observed) }
        }
        #endif
    }

    /// Puts `items` at the foot of the bar this screen currently has, and takes the toolbar away again when the bars
    /// run horizontally. Only the screen on top of a stack owns a toolbar, so a screen that is covered by another
    /// leaves its items installed for when it comes back.
    static func install(_ items: [UIBarButtonItem], on controller: UIViewController) {
        watch(controller)
        let onScreen = controller.viewIfLoaded?.window != nil
        let wanted = items.isEmpty || !onScreen || !controller.ownsVerticalBarFoot ? nil : items
        if controller.toolbarItems != wanted {
            controller.toolbarItems = wanted
        }
        guard controller.navigationController?.topViewController === controller else { return }
        let vertical = wanted != nil
        let hidden = controller.navigationController?.isToolbarHidden ?? true
        if hidden == vertical {
            controller.navigationController?.setToolbarHidden(!vertical, animated: false)
        }
    }

    /// Folds, rotations and resizes move the bars without the screen asking, so every screen that installs a foot is
    /// watched once for the traits that carry the edge.
    private static func watch(_ controller: UIViewController) {
        guard !watched.contains(controller) else { return }
        watched.add(controller)
        observe(controller) { (screen: UIViewController) in
            (screen as? DuoSideBarHost)?.refreshDuoSideBar()
        }
    }

    private static let watched = NSHashTable<UIViewController>.weakObjects()

    /// A one-press item as the bar wants it: a symbol for the eye and a word for the overflow.
    static func item(
        _ title: String,
        symbol: String,
        target: AnyObject?,
        action: Selector,
        keeping: Bool = false
    ) -> UIBarButtonItem {
        let item = UIBarButtonItem(
            title: title,
            image: UIImage(systemName: symbol),
            target: target,
            action: action
        )
        if keeping {
            rank(item, .keep)
        }
        return item
    }

    /// Asks the bar to hold an item ahead of its neighbours, or to hand it to the overflow first.
    static func rank(_ item: UIBarButtonItem, _ rank: Rank) {
        #if canImport(UIKit, _version: 9127.0.85)
        guard #available(iOS 27.0, *) else { return }
        switch rank {
        case .keep:
            item.visibilityPriority = .high
        case .standard:
            item.visibilityPriority = .standard
        case .first:
            item.visibilityPriority = .low
        }
        #endif
    }

    enum Rank { case keep, standard, first }
}

/// A screen that hands its own verbs to the foot of a vertical bar. The container calls ``refreshDuoSideBar()`` whenever
/// the arrangement it built (tabs or sidebar) changes, because the bars change with it and no trait does.
@MainActor
protocol DuoSideBarHost: AnyObject {
    func refreshDuoSideBar()
}

extension UIViewController {
    /// The section container above this screen, so a bar action can change section without knowing how the app arranged
    /// its navigation this time.
    var adaptiveContainer: AdaptiveNavigationContainer? {
        var candidate: UIViewController? = self
        while let current = candidate {
            if let container = current as? AdaptiveNavigationContainer { return container }
            candidate = current.parent
        }
        return nil
    }

    /// True while this screen owns the foot of the side bar: either the app has no tab bar here, or the tab bar is put
    /// away by this screen, which leaves the foot empty for its own verbs.
    var ownsVerticalBarFoot: Bool {
        guard DuoSideBar.isPresent(in: traitCollection) else { return false }
        return tabBarController == nil || hidesBottomBarWhenPushed
    }
}
