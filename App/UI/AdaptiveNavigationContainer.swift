import UIKit
import MidgarCore
import MidgarUI

private enum LayoutConstants {
    static let sidebarMinWidth: CGFloat = 330
    static let sidebarMaxWidth: CGFloat = 380
    static let sidebarPreferredWidthFraction: CGFloat = 0.3
    static let tabBarFontSize: CGFloat = 10
}

final class AdaptiveNavigationContainer: UIViewController {
    private let homeNavigationController: UINavigationController
    private let profileNavigationController: UINavigationController
    private let oracleNavigationController: UINavigationController
    private let libraryNavigationController: UINavigationController
    private let settingsNavigationController: UINavigationController
    private var embeddedTabBarController: UITabBarController?
    private var embeddedSplitViewController: UISplitViewController?
    private lazy var sidebar = AotdSidebar(container: self)
    private var sidebarColumn: MidgarSidebarColumn?
    private let adaptiveLayoutManager = AdaptiveLayoutManager.shared
    private var isSplitLayout: Bool?
    private var isRebuildScheduled = false
    private var selectedIndex = 0
    private var sidebarToggleButtons: [UIBarButtonItem] = []
    private var navigationControllers: [UINavigationController] {
        [
            homeNavigationController,
            profileNavigationController,
            oracleNavigationController,
            libraryNavigationController,
            settingsNavigationController
        ]
    }
    private var visibleSectionIndices: [Int] {
        GenerativeFeatureVisibility.current.showsOracle ? [0, 1, 2, 3, 4] : [0, 1, 3, 4]
    }
    private var visibleNavigationControllers: [UINavigationController] {
        visibleSectionIndices.map { navigationControllers[$0] }
    }
    init(
        homeNav: UINavigationController,
        profileNav: UINavigationController,
        oracleNav: UINavigationController,
        libraryNav: UINavigationController,
        settingsNav: UINavigationController
    ) {
        self.homeNavigationController = homeNav
        self.profileNavigationController = profileNav
        self.oracleNavigationController = oracleNav
        self.libraryNavigationController = libraryNav
        self.settingsNavigationController = settingsNav
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(modelRegionChanged),
            name: MidgarModelRegion.didChangeNotification,
            object: nil
        )
        sidebar.install()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        sidebar.warm()
    }

    /// Each section's stack, in the order of `AotdSidebarOutline.Place`.
    var sidebarStacks: [UINavigationController] { navigationControllers }

    var standingPlace: AotdSidebarOutline.Place { AotdSidebarOutline.Place(rawValue: selectedIndex) ?? .learn }

    /// True while the window is wide enough for the sidebar to stand in a column of its own.
    var standsInColumns: Bool { isSplitLayout ?? wantsSplitLayout }

    /// Opens the drawer, or shuts it: the way in for a screen that carries the button in a header of its own.
    func toggleSidebar() {
        sidebar.toggle()
    }

    /// The app is going somewhere by its own hand, so an open drawer goes at once.
    func leaveSidebar() {
        sidebar.leave()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        rebuildNavigationIfLayoutChanged()
        logBarGeometryProbe()
    }

    /// QA probe: `AOTD_DUO_PROBE=1` writes the window's bar edge and safe insets to the app's log, so a capture run can
    /// say what the system reported instead of guessing from a screenshot.
    private func logBarGeometryProbe() {
        #if DEBUG
        guard ProcessInfo.processInfo.environment["AOTD_DUO_PROBE"] == "1",
              view.bounds.width > 0 else { return }
        MidgarLog.info(
            "Duo probe",
            metadata: [
                "edge": verticalBarEdgeLabel,
                "bounds": String(describing: view.bounds),
                "insets": String(describing: view.safeAreaInsets),
                "width": traitCollection.horizontalSizeClass == .regular ? "regular" : "compact",
                "navBar": String(describing: homeNavigationController.navigationBar.frame),
                "navHidden": String(homeNavigationController.isNavigationBarHidden),
                "toolbar": "\(homeNavigationController.toolbar.isHidden ? "hidden" : "shown")"
            ],
            category: .ui
        )
        #endif
    }

    private var verticalBarEdgeLabel: String {
        #if canImport(UIKit, _version: 9127.0.85)
        if #available(iOS 27.1, *) { return "\(traitCollection.verticalBarEdge)" }
        #endif
        return "unspecified"
    }

    @objc private func modelRegionChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.rebuildForVisibleSections()
        }
    }

    /// The Oracle section comes and goes with the region, so the arrangement is rebuilt when it flips; a section that
    /// left is replaced by Learn.
    private func rebuildForVisibleSections() {
        guard let split = isSplitLayout else { return }
        if !visibleSectionIndices.contains(selectedIndex) {
            selectedIndex = 0
        }
        applyLayout(split: split)
    }
    /// The arrangement follows the width this window has right now, so a fold, a rotation or a
    /// resized window can swap the tab bar for the sidebar and back. The selected section and the
    /// navigation stacks survive the swap.
    private func rebuildNavigationIfLayoutChanged() {
        guard isSplitLayout != wantsSplitLayout, !isRebuildScheduled else { return }
        guard isSplitLayout != nil else {
            applyLayout(split: wantsSplitLayout)
            return
        }
        isRebuildScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            isRebuildScheduled = false
            guard isSplitLayout != wantsSplitLayout else { return }
            applyLayout(split: wantsSplitLayout)
        }
    }
    private var wantsSplitLayout: Bool {
        adaptiveLayoutManager.shouldUseSplitView(for: traitCollection, windowWidth: view.bounds.width)
    }
    private func applyLayout(split: Bool) {
        isSplitLayout = split
        detachEmbeddedControllers()
        if split {
            setupSplitViewController()
        } else {
            setupTabBarController()
        }
        selectViewController(at: selectedIndex)
        refreshSideBars()
        sidebar.arrangementChanged()
    }

    /// The arrangement swapped tabs for a sidebar, or back, so the foot of the bar belongs to a different bar than it
    /// did a moment ago. Every section re-reads it because no trait moves when only the container changes.
    private func refreshSideBars() {
        for navigationController in navigationControllers {
            (navigationController.topViewController as? DuoSideBarHost)?.refreshDuoSideBar()
        }
    }
    private func detachEmbeddedControllers() {
        children.forEach { child in
            child.willMove(toParent: nil)
            child.view.removeFromSuperview()
            child.removeFromParent()
        }
        navigationControllers.forEach { navigationController in
            navigationController.willMove(toParent: nil)
            navigationController.view.removeFromSuperview()
            navigationController.removeFromParent()
        }
        clearSidebarToggleButtons()
    }
    private func clearSidebarToggleButtons() {
        for navigationController in navigationControllers {
            guard let item = navigationController.viewControllers.first?.navigationItem,
                  let button = item.leftBarButtonItem,
                  sidebarToggleButtons.contains(button) else { continue }
            item.leftBarButtonItem = nil
            item.leftItemsSupplementBackButton = false
        }
        sidebarToggleButtons = []
    }
    private func setupTabBarController() {
        let tabBar = UITabBarController()
        homeNavigationController.tabBarItem = UITabBarItem(
            title: String(localized: "Learn"),
            image: UIImage(systemName: "book.fill"),
            selectedImage: UIImage(systemName: "book.fill")
        )
        profileNavigationController.tabBarItem = UITabBarItem(
            title: String(localized: "Profile"),
            image: UIImage(systemName: "person.circle.fill"),
            selectedImage: UIImage(systemName: "person.circle.fill")
        )
        oracleNavigationController.tabBarItem = UITabBarItem(
            title: String(localized: "Oracle"),
            image: UIImage(systemName: "bubble.left.and.exclamationmark.bubble.right.fill"),
            selectedImage: UIImage(systemName: "bubble.left.and.exclamationmark.bubble.right.fill")
        )
        libraryNavigationController.tabBarItem = UITabBarItem(
            title: String(localized: "Library"),
            image: UIImage(systemName: "books.vertical"),
            selectedImage: UIImage(systemName: "books.vertical")
        )
        settingsNavigationController.tabBarItem = UITabBarItem(
            title: String(localized: "Settings"),
            image: UIImage(systemName: "gearshape.fill"),
            selectedImage: UIImage(systemName: "gearshape.fill")
        )
        tabBar.viewControllers = visibleNavigationControllers
        tabBar.delegate = self
        configureTabBarAppearance(tabBar.tabBar)
        addChild(tabBar)
        view.addSubview(tabBar.view)
        tabBar.view.frame = view.bounds
        tabBar.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        tabBar.didMove(toParent: self)
        self.embeddedTabBarController = tabBar
        self.embeddedSplitViewController = nil
        self.sidebarColumn = nil
    }
    private func setupSplitViewController() {
        let splitVC = UISplitViewController(style: .doubleColumn)
        let column = sidebar.column()
        splitVC.setViewController(column, for: .primary)
        splitVC.setViewController(homeNavigationController, for: .secondary)
        splitVC.preferredDisplayMode = .oneBesideSecondary
        splitVC.preferredSplitBehavior = .tile
        splitVC.presentsWithGesture = true
        applySidebarWidths(to: splitVC)
        if needsOwnSidebarToggle {
            addSidebarToggleButtons(to: splitVC)
        }
        splitVC.view.backgroundColor = PapyrusDesignSystem.Colors.background
        addChild(splitVC)
        view.addSubview(splitVC.view)
        splitVC.view.frame = view.bounds
        splitVC.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        splitVC.didMove(toParent: self)
        self.embeddedSplitViewController = splitVC
        self.sidebarColumn = column
        self.embeddedTabBarController = nil
    }
    /// From iPadOS 26 the split view draws its own sidebar toggle in the bar; adding ours put an empty second button
    /// beside the title of every section.
    private var needsOwnSidebarToggle: Bool {
        guard adaptiveLayoutManager.isIPad else { return false }
        if #available(iOS 26.0, *) {
            return false
        }
        return true
    }

    /// iPad keeps its tuned sidebar widths. Everywhere else the system sizes the columns, which is
    /// what lets a folding iPhone rebalance them around the fold.
    private func applySidebarWidths(to splitViewController: UISplitViewController) {
        guard adaptiveLayoutManager.isIPad else { return }
        splitViewController.minimumPrimaryColumnWidth = LayoutConstants.sidebarMinWidth
        splitViewController.preferredPrimaryColumnWidthFraction = LayoutConstants.sidebarPreferredWidthFraction
        splitViewController.maximumPrimaryColumnWidth = LayoutConstants.sidebarMaxWidth
    }
    /// On iOS 26+ the system's floating Liquid Glass tab bar is used as-is; forcing
    /// an opaque background would suppress the material entirely.
    private func configureTabBarAppearance(_ tabBar: UITabBar) {
        if #available(iOS 26.0, *) {
            tabBar.tintColor = PapyrusDesignSystem.Colors.goldLeaf
            return
        }
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = PapyrusDesignSystem.Colors.Dynamic.cardBackground
        appearance.shadowColor = PapyrusDesignSystem.Colors.aged
        let itemAppearance = UITabBarItemAppearance()
        itemAppearance.normal.iconColor = PapyrusDesignSystem.Colors.tertiaryText
        itemAppearance.normal.titleTextAttributes = [
            .foregroundColor: PapyrusDesignSystem.Colors.tertiaryText,
            .font: UIFont.systemFont(ofSize: LayoutConstants.tabBarFontSize, weight: .medium)
        ]
        itemAppearance.selected.iconColor = PapyrusDesignSystem.Colors.goldLeaf
        itemAppearance.selected.titleTextAttributes = [
            .foregroundColor: PapyrusDesignSystem.Colors.goldLeaf,
            .font: UIFont.systemFont(ofSize: LayoutConstants.tabBarFontSize, weight: .bold)
        ]
        appearance.stackedLayoutAppearance = itemAppearance
        appearance.inlineLayoutAppearance = itemAppearance
        appearance.compactInlineLayoutAppearance = itemAppearance
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
        tabBar.tintColor = PapyrusDesignSystem.Colors.goldLeaf
    }
    private func addSidebarToggleButtons(to splitViewController: UISplitViewController) {
        for navController in navigationControllers {
            if let rootVC = navController.viewControllers.first {
                rootVC.navigationItem.leftBarButtonItem = splitViewController.displayModeButtonItem
                rootVC.navigationItem.leftItemsSupplementBackButton = true
                sidebarToggleButtons.append(splitViewController.displayModeButtonItem)
            }
        }
    }
    func selectViewController(at index: Int) {
        guard navigationControllers.indices.contains(index) else { return }
        let target = visibleSectionIndices.contains(index) ? index : 0
        selectedIndex = target
        if let tabBar = embeddedTabBarController {
            tabBar.selectedIndex = visibleSectionIndices.firstIndex(of: target) ?? 0
        } else if let split = embeddedSplitViewController {
            split.setViewController(navigationControllers[target], for: .secondary)
            sidebarColumn?.stand()
        }
        refreshSideBars()
    }
}
extension AdaptiveNavigationContainer: UITabBarControllerDelegate {
    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        if let index = navigationControllers.firstIndex(where: { $0 === viewController }) {
            selectedIndex = index
        }
    }
}
extension AdaptiveNavigationContainer {
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        switch action {
        case #selector(showOracleFromMenu(_:)):
            return GenerativeFeatureVisibility.current.showsOracle
        case #selector(showJudgmentFromMenu(_:)), #selector(showDailyOmenFromMenu(_:)), #selector(showSettingsFromMenu(_:)):
            return true
        default:
            return super.canPerformAction(action, withSender: sender)
        }
    }

    /// The menu bar's Judgment, whether or not one has been taken: a saved verdict is shown, a new soul is weighed.
    @objc func showJudgmentFromMenu(_ sender: Any?) {
        (view.window?.windowScene?.delegate as? SceneDelegate)?.presentJudgment(reviewing: JudgmentStore().verdict != nil)
    }

    /// Today's omen waits at the top of Learn, so Learn comes all the way back to its header.
    @objc func showDailyOmenFromMenu(_ sender: Any?) {
        selectViewController(at: 0)
        homeNavigationController.popToRootViewController(animated: false)
        (homeNavigationController.viewControllers.first as? HomeViewController)?.revealDailyOmen()
    }

    @objc func showOracleFromMenu(_ sender: Any?) {
        selectViewController(at: 2)
    }

    @objc func showSettingsFromMenu(_ sender: Any?) {
        selectViewController(at: 4)
    }
}
