import UIKit
import MidgarBoardUI
import MidgarCore
import MidgarUI
import AppOfTheDeadCore

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?
    var learningPathCoordinator: LearningPathCoordinator?
    private let databaseManager = DatabaseManager.shared
    private weak var rootContainer: AdaptiveNavigationContainer?
    private weak var homeViewController: HomeViewController?
    private weak var oracleViewController: OracleViewController?
    private var openingCurtain: OpeningCurtain?
    
    private struct SessionState {
        static let currentBeliefSystemKey = "currentBeliefSystemId"
    }

    func scene(
        _ scene: UIScene, willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = (scene as? UIWindowScene) else { return }
        
        MidgarLog.info("Scene will connect to session", category: .ui)
        let sceneSetupActivity = Diagnostics.beginActivity("SceneSetup")
        
        self.window = UIWindow(windowScene: windowScene)
        window?.overrideUserInterfaceStyle = .dark
        window?.tintColor = UIColor.Papyrus.gold

        guard OpeningPolicy.shouldShow(firstRun: shouldPresentWelcome(), demoRoute: isRunningDemoRoute) else {
            buildApp(windowScene: windowScene, connectionOptions: connectionOptions, sceneSetupActivity: sceneSetupActivity)
            return
        }
        raiseOpening(over: windowScene)
        DispatchQueue.main.async { [self] in
            buildApp(windowScene: windowScene, connectionOptions: connectionOptions, sceneSetupActivity: sceneSetupActivity)
            openingCurtain?.letTheAppShowThrough()
        }
    }

    /// Raises the opening above where the app's window will be. The app is built a turn later, so the opening's first
    /// frame reaches the screen before that work starts.
    private func raiseOpening(over windowScene: UIWindowScene) {
        let curtain = OpeningCurtain(windowScene: windowScene) { [weak self] in
            self?.openingCurtain = nil
        }
        openingCurtain = curtain
        curtain.raise()
    }

    private func buildApp(windowScene: UIWindowScene, connectionOptions: UIScene.ConnectionOptions, sceneSetupActivity: Diagnostics.Activity) {
        let contentLoaderActivity = Diagnostics.beginActivity("ContentLoader.init")
        let contentLoader = ContentLoader()
        Diagnostics.endActivity("ContentLoader.init", since: contentLoaderActivity)
        
        
        databaseManager.setContentLoader(contentLoader)
        
        
        generateBooksInBackgroundUnlessDemo(contentLoader: contentLoader)
        
        
        let homeActivity = Diagnostics.beginActivity("HomeViewController.setup")
        let homeViewModel = HomeViewModel(
            databaseManager: databaseManager,
            contentLoader: contentLoader
        )
        let homeViewController = HomeViewController(viewModel: homeViewModel)
        let homeNavigationController = UINavigationController(rootViewController: homeViewController)
        Diagnostics.endActivity("HomeViewController.setup", since: homeActivity)
        
        
        let profileActivity = Diagnostics.beginActivity("ProfileViewController.setup")
        let profileViewModel = ProfileViewModel(databaseManager: databaseManager)
        let profileViewController = ProfileViewController(viewModel: profileViewModel)
        let profileNavigationController = UINavigationController(rootViewController: profileViewController)
        Diagnostics.endActivity("ProfileViewController.setup", since: profileActivity)
        
        
        let settingsViewController = SettingsViewController()
        let settingsNavigationController = UINavigationController(rootViewController: settingsViewController)
        
        
        let oracleViewController = OracleViewController()
        let oracleNavigationController = UINavigationController(rootViewController: oracleViewController)
        
        
        let libraryActivity = Diagnostics.beginActivity("BookLibraryViewController.setup")
        let libraryViewModel = BookLibraryViewModel(
            userId: databaseManager.fetchUser()?.id ?? "",
            databaseManager: databaseManager,
            contentLoader: contentLoader
        )
        let libraryViewController = BookLibraryViewController(viewModel: libraryViewModel)
        let libraryNavigationController = UINavigationController(rootViewController: libraryViewController)
        Diagnostics.endActivity("BookLibraryViewController.setup", since: libraryActivity)
        
        
        // Create adaptive navigation container
        let adaptiveContainer = AdaptiveNavigationContainer(
            homeNav: homeNavigationController,
            profileNav: profileNavigationController,
            oracleNav: oracleNavigationController,
            libraryNav: libraryNavigationController,
            settingsNav: settingsNavigationController
        )
        
        
        configureNavigationBarAppearance()
        
        
        setupNavigationFlow(
            homeViewModel: homeViewModel,
            navigationController: homeNavigationController,
            contentLoader: contentLoader
        )
        
        self.window?.rootViewController = adaptiveContainer
        self.window?.makeKeyAndVisible()
        rootContainer = adaptiveContainer
        self.homeViewController = homeViewController
        self.oracleViewController = oracleViewController

        _ = AchievementNotificationManager.shared

        if shouldPresentWelcome() || openingCurtain != nil {
            GameCenterManager.shared.deferAuthentication()
            presentWelcome(over: adaptiveContainer, homeViewModel: homeViewModel)
        } else if !isRunningDemoRoute {
            GameCenterManager.shared.authenticate()
        }

        presentDemoRouteIfRequested(
            over: adaptiveContainer,
            homeNavigation: homeNavigationController,
            oracleNavigation: oracleNavigationController,
            homeViewModel: homeViewModel,
            contentLoader: contentLoader
        )

        UserDefaults.standard.removeObject(forKey: SessionState.currentBeliefSystemKey)

        if let url = connectionOptions.urlContexts.first?.url {
            DispatchQueue.main.async { [weak self] in
                self?.open(url)
            }
        }
        MidgarBugBoard.handle(connectionOptions)
        
        Diagnostics.endActivity("SceneSetup", since: sceneSetupActivity, metadata: [
            "viewControllerCount": 5
        ])
        MidgarLog.info("Scene setup complete", category: .ui)
    }
    
    private func shouldPresentWelcome() -> Bool {
        guard !isRunningDemoRoute else { return false }
        return FirstRunWelcome().shouldPresent(hasExistingProgress: hasExistingProgress())
    }

    private var isRunningDemoRoute: Bool {
        #if DEBUG
        DemoWorld.isActive
        #else
        false
        #endif
    }

    /// Books are generated once, off the main thread. The screenshot rig builds them up front
    /// instead, so the library is complete on the first frame.
    private func generateBooksInBackgroundUnlessDemo(contentLoader: ContentLoader) {
        #if DEBUG
        if DemoWorld.isActive {
            DemoWorld.prepare(database: databaseManager, contentLoader: contentLoader)
            return
        }
        #endif
        DispatchQueue.global(qos: .background).async {
            let bookGenerator = BookContentGenerator(
                databaseManager: self.databaseManager,
                contentLoader: contentLoader
            )
            bookGenerator.generateAndSaveAllBooks()
        }
    }

    private func hasExistingProgress() -> Bool {
        guard let user = databaseManager.fetchUser() else { return false }
        return user.totalXP > 0 || !databaseManager.fetchProgress(for: user.id).isEmpty
    }

    /// The first run is the Judgment. Skipping it starts the free Judaism path's first lesson, as 1.x did; finishing it
    /// goes where the verdict points.
    private func presentWelcome(over root: AdaptiveNavigationContainer, homeViewModel: HomeViewModel) {
        FirstRunWelcome().markCompleted()
        let judgment = JudgmentViewController(viewModel: JudgmentViewModel(entry: .firstRun)) { [weak self, weak root, weak homeViewModel] outcome in
            Diagnostics.logUserAction("welcomeFinished", parameters: ["outcome": "\(outcome)"])
            root?.dismiss(animated: true) {
                GameCenterManager.shared.resumeDeferredAuthentication()
                if outcome == .skipped {
                    self?.startFreePath(homeViewModel: homeViewModel)
                } else {
                    self?.route(outcome)
                }
            }
        }
        root.present(judgment, animated: false)
        MidgarLog.info("Presented the first-run Judgment", category: .ui)
    }

    private func startFreePath(homeViewModel: HomeViewModel?) {
        guard let judaism = DatabaseManager.shared.loadBeliefSystems().first(where: { $0.id == "judaism" }) else {
            MidgarLog.error("Welcome could not find the Judaism path; landing on Home", category: .ui)
            return
        }
        homeViewModel?.onPathSelected?(judaism)
    }

    /// Sends the person where they chose to go from the Judgment.
    func route(_ outcome: JudgmentOutcome) {
        switch outcome {
        case .skipped, .done:
            return
        case .path(let pathId):
            rootContainer?.selectViewController(at: 0)
            homeViewController?.openPath(withId: pathId)
        case .oracle(let deityId):
            guard GenerativeFeatureVisibility.current.showsOracle else { return }
            rootContainer?.selectViewController(at: 2)
            let draft = JudgmentStore().verdict.map {
                String(localized: "The Judgment named me \(JudgmentCopy.archetypeName($0.archetype)). What does that say about my soul?")
            }
            oracleViewController?.openConversation(withDeityId: deityId, draft: draft)
        }
    }

    /// Presents the Judgment from anywhere: on a saved verdict to look at it, or fresh to take it again.
    func presentJudgment(reviewing: Bool) {
        guard let root = rootContainer else { return }
        let entry: JudgmentViewModel.Entry
        if reviewing, let verdict = JudgmentStore().verdict {
            entry = .review(verdict)
        } else {
            entry = .retake
        }
        let judgment = JudgmentViewController(viewModel: JudgmentViewModel(entry: entry)) { [weak self, weak root] outcome in
            root?.dismiss(animated: true) {
                self?.route(outcome)
            }
        }
        let presenter = root.presentedViewController ?? root
        presenter.present(judgment, animated: true)
    }

    private func setupNavigationFlow(
        homeViewModel: HomeViewModel,
        navigationController: UINavigationController,
        contentLoader: ContentLoader
    ) {
        homeViewModel.onPathSelected = { [weak self, weak navigationController] beliefSystem in
            guard let self = self, let navigationController = navigationController else { return }
            self.startLearningPath(
                beliefSystem: beliefSystem,
                navigationController: navigationController,
                contentLoader: contentLoader
            )
        }
    }
    
    /// Goes straight on with a path's next lesson, for a card that names that lesson.
    func goOn(withPath id: String) {
        guard let home = homeViewController, let navigation = home.navigationController,
              let beliefSystem = databaseManager.getBeliefSystem(by: id) else { return }
        startLearningPath(
            beliefSystem: beliefSystem, navigationController: navigation, contentLoader: home.viewModel.contentLoader, atNextLesson: true)
    }

    private func startLearningPath(
        beliefSystem: BeliefSystem,
        navigationController: UINavigationController,
        contentLoader: ContentLoader,
        atNextLesson: Bool = false
    ) {
        Diagnostics.logUserAction("startLearningPath", parameters: [
            "beliefSystemId": beliefSystem.id,
            "beliefSystemName": beliefSystem.name
        ], category: .learning)
        
        
        UserDefaults.standard.set(beliefSystem.id, forKey: SessionState.currentBeliefSystemKey)
        
        learningPathCoordinator = LearningPathCoordinator(
            navigationController: navigationController,
            beliefSystem: beliefSystem,
            contentLoader: contentLoader
        )
        
        learningPathCoordinator?.start(atNextLesson: atNextLesson)
    }
    
    /// The one quick action on the app's Home Screen icon opens the bug board.
    func windowScene(
        _ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(MidgarBugBoard.handle(shortcutItem))
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let url = URLContexts.first?.url else { return }
        open(url)
    }

    /// Clears whatever is on screen and routes to the linked destination, so an in-app event card
    /// lands on its path no matter where the app was left.
    private func open(_ url: URL) {
        guard let link = DeepLink(url: url) else {
            MidgarLog.notice("Ignored unrecognized URL \(url.absoluteString)", category: .ui)
            return
        }
        Diagnostics.logUserAction("openDeepLink", parameters: ["url": url.absoluteString])
        GameCenterManager.shared.resumeDeferredAuthentication()
        rootContainer?.leaveSidebar()
        switch link {
        case .path(let beliefSystemId):
            rootContainer?.dismiss(animated: false)
            rootContainer?.selectViewController(at: 0)
            homeViewController?.openPath(withId: beliefSystemId)
        case .judgment:
            rootContainer?.dismiss(animated: false)
            presentJudgment(reviewing: false)
        }
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        MidgarLog.info("Scene did enter background", category: .ui)
        
    }
    
    func sceneWillEnterForeground(_ scene: UIScene) {
        MidgarLog.info("Scene will enter foreground", category: .ui)
        Task(priority: .utility) { await IconProvider.warm() }
        GameCenterManager.shared.synchronize()
        AotdMidgar.shared.refreshModelRegion()
    }
    
    func sceneDidBecomeActive(_ scene: UIScene) {
        MidgarLog.info("Scene did become active", category: .ui)
    }

    /// The scene already knows the new display's size while the window still wears the old one, so the move is
    /// settled here instead of on the next layout pass, which would show the phone layout on the wide panel.
    @available(iOS 26.0, *)
    func windowScene(
        _ windowScene: UIWindowScene, didUpdateEffectiveGeometry previousEffectiveGeometry: UIWindowScene.Geometry
    ) {
        guard !windowScene.effectiveGeometry.isInteractivelyResizing else { return }
        MidgarDisplayMove.perform(in: window)
    }
    
    private func presentDemoRouteIfRequested(
        over root: AdaptiveNavigationContainer,
        homeNavigation: UINavigationController,
        oracleNavigation: UINavigationController,
        homeViewModel: HomeViewModel,
        contentLoader: ContentLoader
    ) {
        #if DEBUG
        let context = DemoContext(
            root: root,
            homeNavigation: homeNavigation,
            oracleNavigation: oracleNavigation,
            homeViewModel: homeViewModel,
            contentLoader: contentLoader
        )
        if DemoWalk.isRequested {
            DemoWalk.start(context: context)
        } else if DemoScroll.isRequested {
            DemoScroll.start(context: context)
        } else {
            DemoWorld.present(context)
        }
        #endif
    }

    /// On iOS 26+ navigation bars keep the system Liquid Glass material; only the
    /// tint and the title's face are branded. Forcing an opaque background would suppress the glass.
    private func configureNavigationBarAppearance() {
        let titleFont = PapyrusDesignSystem.Typography.barTitle
        if #available(iOS 26.0, *) {
            UINavigationBar.appearance().titleTextAttributes = [.font: titleFont, .foregroundColor: UIColor.Papyrus.primaryText]
            UINavigationBar.appearance().tintColor = UIColor.Papyrus.gold
            return
        }
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        
        
        appearance.backgroundColor = UIColor.Papyrus.cardBackground
        
        
        appearance.titleTextAttributes = [
            .foregroundColor: UIColor.Papyrus.primaryText,
            .font: titleFont
        ]
        
        appearance.largeTitleTextAttributes = [
            .foregroundColor: UIColor.Papyrus.primaryText,
            .font: PapyrusDesignSystem.Typography.serif(34, weight: .bold)
        ]
        
        
        let buttonAppearance = UIBarButtonItemAppearance()
        buttonAppearance.normal.titleTextAttributes = [
            .foregroundColor: UIColor.Papyrus.gold
        ]
        appearance.buttonAppearance = buttonAppearance
        
        
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
        UINavigationBar.appearance().tintColor = UIColor.Papyrus.gold
    }

}
