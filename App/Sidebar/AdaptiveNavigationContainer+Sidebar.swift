import UIKit

/// What the sidebar asks of the container: where the person stands, the screen it may open over, and the way to each
/// place.
extension AdaptiveNavigationContainer {
    /// The screen in front while the sidebar may open over it: a section's first screen at rest with nothing over it.
    var sidebarFront: UIViewController? {
        let stack = sidebarStacks[standingPlace.rawValue]
        guard presentedViewController == nil, stack.presentedViewController == nil, stack.transitionCoordinator == nil,
              stack.viewControllers.count == 1 else { return nil }
        return stack.topViewController
    }

    var home: HomeViewController? {
        first(of: .learn) as? HomeViewController
    }

    /// Goes to a section as a tab does: as it was left, a lesson half done included, and, when it is already in front,
    /// back to its first screen.
    func go(to place: AotdSidebarOutline.Place) {
        guard place != standingPlace else {
            sidebarStacks[place.rawValue].popToRootViewController(animated: true)
            return
        }
        selectViewController(at: place.rawValue)
    }

    /// Brings a section forward on its first screen, for something that opens from there.
    private func show(_ place: AotdSidebarOutline.Place) {
        selectViewController(at: place.rawValue)
        sidebarStacks[place.rawValue].popToRootViewController(animated: false)
    }

    /// Opens the next lesson of a path, with the path's map behind it to come back to.
    func goOn(withPath id: String) {
        show(.learn)
        sceneDelegate?.goOn(withPath: id)
    }

    func openPath(_ id: String) {
        show(.learn)
        home?.openPath(withId: id)
    }

    func reviewMistakes(inPath id: String) {
        show(.learn)
        home?.reviewMistakes(inPath: id)
    }

    func openBook(_ id: String) {
        show(.library)
        (first(of: .library) as? BookLibraryViewController)?.openBook(withId: id)
    }

    func openGuide(_ id: String) {
        show(.oracle)
        (first(of: .oracle) as? OracleViewController)?.openConversation(withDeityId: id)
    }

    private func first(of place: AotdSidebarOutline.Place) -> UIViewController? {
        sidebarStacks[place.rawValue].viewControllers.first
    }

    private var sceneDelegate: SceneDelegate? {
        view.window?.windowScene?.delegate as? SceneDelegate
    }
}
