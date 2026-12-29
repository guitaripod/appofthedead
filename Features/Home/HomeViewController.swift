import UIKit
import MidgarCore
import MidgarOffersUI
import AppOfTheDeadCore
final class HomeViewController: UIViewController {
    let viewModel: HomeViewModel
    let omenService = DailyOmenService()
    var mistakeReviewCoordinator: MistakeReviewCoordinator?
    var currentLayoutPreference: ViewLayoutPreference = .grid
    private var cachedOmen: DailyOmen?
    private var cachedOmenDay: Date?
    lazy var collectionView: UICollectionView = {
        let layout = createCompositionalLayout()
        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.delegate = self
        collectionView.allowsFocus = true
        return collectionView
    }()
    private lazy var collectionDataSource = createCollectionDataSource()
    init(viewModel: HomeViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        Diagnostics.logViewControllerLifecycle("HomeViewController", event: "viewDidLoad")
        currentLayoutPreference = ViewLayoutPreference.preferredLayout(for: traitCollection)
        setupUI()
        bindViewModel()
        setupNotifications()
        installSideBar()
        welcomeCampaigns()
    }

    /// Gives a campaign its ribbon over Home. It waits while the Premium Week or a purchase holds everything open.
    private func welcomeCampaigns() {
        MidgarOfferRibbon.attach(to: self, isGoodMoment: { !StoreAccess.shared.hasEverythingOpen }) { [weak self] _ in
            self?.present(PaywallViewController(reason: .campaign), animated: true)
        }
    }

    /// The screen's own verbs at the foot of the vertical bar, so the right thumb never has to cross the display for
    /// them: the Judgment, the Oracle, the Library and the person's standing.
    private func installSideBar() {
        let items = [
            DuoSideBar.item(String(localized: "Judgment"), symbol: "scalemass.fill", target: self, action: #selector(openJudgmentFromSideBar), keeping: true),
            DuoSideBar.item(String(localized: "Oracle"), symbol: "bubble.left.and.exclamationmark.bubble.right.fill", target: self, action: #selector(openOracleFromSideBar)),
            DuoSideBar.item(String(localized: "Library"), symbol: "books.vertical.fill", target: self, action: #selector(openLibraryFromSideBar)),
            DuoSideBar.item(String(localized: "Profile"), symbol: "person.crop.circle.fill", target: self, action: #selector(openProfileFromSideBar))
        ]
        DuoSideBar.install(items, on: self)
    }

    @objc private func openJudgmentFromSideBar() {
        Diagnostics.logUserAction("judgmentSideBarTapped")
        judgmentCardTapped(reviewing: JudgmentStore().verdict != nil)
    }

    @objc private func openOracleFromSideBar() {
        Diagnostics.logUserAction("oracleSideBarTapped")
        adaptiveContainer?.selectViewController(at: 2)
    }

    @objc private func openLibraryFromSideBar() {
        Diagnostics.logUserAction("librarySideBarTapped")
        adaptiveContainer?.selectViewController(at: 3)
    }

    @objc private func openProfileFromSideBar() {
        Diagnostics.logUserAction("profileSideBarTapped")
        adaptiveContainer?.selectViewController(at: 1)
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        Diagnostics.logViewControllerLifecycle("HomeViewController", event: "viewWillAppear")
        let adaptiveManager = AdaptiveLayoutManager.shared
        if !adaptiveManager.shouldUseSplitView(for: traitCollection, windowWidth: view.window?.bounds.width ?? view.bounds.width) {
            navigationController?.setNavigationBarHidden(true, animated: animated)
        } else {
            navigationController?.setNavigationBarHidden(false, animated: animated)
            title = String(localized: "Learn")
        }
        updateLayoutForCurrentDevice()
        viewModel.loadData()
        installSideBar()
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        MidgarSignals.noteScreen("home")
        announcePremiumWeekEndIfDue()
    }

    /// Once, after the Premium Week ends for someone who bought nothing, the plans say so.
    private func announcePremiumWeekEndIfDue() {
        guard presentedViewController == nil,
              PremiumWeekPass.shared.takeEndAnnouncement(ownsAllAccess: StoreAccess.shared.hasAllAccess) else { return }
        Diagnostics.logUserAction("premiumWeekEndAnnounced", category: .purchases)
        present(PaywallViewController(reason: .premiumWeekEnded), animated: true)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.horizontalSizeClass != previousTraitCollection?.horizontalSizeClass ||
           traitCollection.verticalSizeClass != previousTraitCollection?.verticalSizeClass {
            updateLayoutForCurrentDevice()
        }
    }
    private func updateLayoutForCurrentDevice() {
        let preferredLayout = ViewLayoutPreference.preferredLayout(for: traitCollection)
        if currentLayoutPreference != preferredLayout {
            currentLayoutPreference = preferredLayout
            collectionView.collectionViewLayout.invalidateLayout()
            applySnapshot()
        }
    }
    private func setupUI() {
        view.backgroundColor = UIColor.Papyrus.background
        let backdrop = UnderworldBackdropView(seed: 3)
        backdrop.translatesAutoresizingMaskIntoConstraints = false
        backdrop.glowCenter = CGPoint(x: 0.85, y: -0.1)
        backdrop.glowIntensity = 0.16
        view.addSubview(backdrop)
        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            backdrop.topAnchor.constraint(equalTo: view.topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            backdrop.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }
    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePurchaseCompleted(_:)),
            name: StoreManager.purchaseCompletedNotification,
            object: nil
        )
        for name in [PremiumWeekPass.changedNotification, JudgmentStore.changedNotification, StoreManager.entitlementsUpdatedNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(handleDashboardChange), name: name, object: nil)
        }
    }

    @objc private func handleDashboardChange() {
        DispatchQueue.main.async { [weak self] in
            self?.viewModel.loadData()
            self?.updateHeader()
        }
    }
    @objc private func handlePurchaseCompleted(_ notification: Notification) {
        if let productId = notification.object as? ProductIdentifier,
           productId.beliefSystemId != nil {
            DispatchQueue.main.async { [weak self] in
                self?.collectionView.setContentOffset(.zero, animated: true)
            }
        }
    }
    private func bindViewModel() {
        viewModel.onDataUpdate = { [weak self] in
            DispatchQueue.main.async {
                self?.applySnapshot()
                self?.updateHeader()
            }
        }
        viewModel.onUserDataUpdate = { [weak self] user in
            DispatchQueue.main.async {
                self?.updateHeader()
            }
        }
    }
    /// Refreshes the header from the current dashboard without rebuilding a single path row: the stats, the verdict and
    /// the day's omen change far more often than the list does.
    private func updateHeader() {
        let visible = collectionView.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionHeader)
        for case let header as HomeHeaderView in visible {
            header.configure(dashboard())
        }
        guard !visible.isEmpty else { return }
        let context = UICollectionViewLayoutInvalidationContext()
        context.invalidateSupplementaryElements(
            ofKind: UICollectionView.elementKindSectionHeader,
            at: [IndexPath(item: 0, section: 0)])
        collectionView.collectionViewLayout.invalidateLayout(with: context)
    }
    private func createCompositionalLayout() -> UICollectionViewLayout {
        let configuration = UICollectionViewCompositionalLayoutConfiguration()
        configuration.interSectionSpacing = 0
        return UICollectionViewCompositionalLayout(sectionProvider: { [weak self] sectionIndex, layoutEnvironment in
            guard let self = self else { return nil }
            let layoutManager = AdaptiveLayoutManager.shared
            let traitCollection = layoutEnvironment.traitCollection
            let containerWidth = layoutEnvironment.container.effectiveContentSize.width
            let windowWidth = self.view.window?.bounds.width ?? containerWidth
            let tabletLayout = layoutManager.usesTabletLayout(traitCollection)
            let columnCount: Int
            switch self.currentLayoutPreference {
            case .wideGrid:
                columnCount = layoutManager.gridColumnCount(for: traitCollection, windowWidth: windowWidth, containerWidth: containerWidth)
            case .compactGrid:
                columnCount = min(3, layoutManager.gridColumnCount(for: traitCollection, windowWidth: windowWidth, containerWidth: containerWidth))
            case .grid:
                columnCount = 2
            case .list, .sidebarList:
                columnCount = 1
            }
            let spacing = layoutManager.spacing(for: .medium, traitCollection: traitCollection)
            let insets = layoutManager.contentInsets(for: traitCollection)
            if columnCount > 1 {
                let rowWidth = containerWidth - insets.left - insets.right
                let cardWidth = (rowWidth - spacing * CGFloat(columnCount - 1)) / CGFloat(columnCount)
                let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
                    widthDimension: .absolute(cardWidth.rounded(.down)),
                    heightDimension: .fractionalHeight(1.0)
                ))
                let groupHeight = PathCollectionViewCell.height(isTablet: tabletLayout, traits: traitCollection)
                let groupSize = NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1.0),
                    heightDimension: .absolute(groupHeight)
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: groupSize,
                    repeatingSubitem: item,
                    count: columnCount
                )
                group.interItemSpacing = .flexible(spacing)
                let section = NSCollectionLayoutSection(group: group)
                section.contentInsets = NSDirectionalEdgeInsets(
                    top: 0,
                    leading: insets.left,
                    bottom: insets.bottom,
                    trailing: insets.right
                )
                section.interGroupSpacing = spacing
                let headerHeight: CGFloat = tabletLayout ? 140 : 120
                let headerSize = NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1.0),
                    heightDimension: .estimated(headerHeight)
                )
                let header = NSCollectionLayoutBoundarySupplementaryItem(
                    layoutSize: headerSize,
                    elementKind: UICollectionView.elementKindSectionHeader,
                    alignment: .top
                )
                header.pinToVisibleBounds = false
                section.boundarySupplementaryItems = [header]
                return section
            } else {
                let itemHeight: CGFloat = tabletLayout ? 120 : 100
                let itemSize = NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1.0),
                    heightDimension: .estimated(itemHeight)
                )
                let item = NSCollectionLayoutItem(layoutSize: itemSize)
                let groupSize = NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1.0),
                    heightDimension: .estimated(itemHeight)
                )
                let group = NSCollectionLayoutGroup.vertical(
                    layoutSize: groupSize,
                    subitems: [item]
                )
                let section = NSCollectionLayoutSection(group: group)
                section.contentInsets = NSDirectionalEdgeInsets(
                    top: 0,
                    leading: insets.left,
                    bottom: insets.bottom,
                    trailing: insets.right
                )
                section.interGroupSpacing = spacing/2
                let headerHeight: CGFloat = tabletLayout ? 140 : 120
                let headerSize = NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1.0),
                    heightDimension: .estimated(headerHeight)
                )
                let header = NSCollectionLayoutBoundarySupplementaryItem(
                    layoutSize: headerSize,
                    elementKind: UICollectionView.elementKindSectionHeader,
                    alignment: .top
                )
                header.pinToVisibleBounds = false
                section.boundarySupplementaryItems = [header]
                return section
            }
        }, configuration: configuration)
    }
    private func createCollectionDataSource() -> UICollectionViewDiffableDataSource<Section, PathItem> {
        let gridCellRegistration = UICollectionView.CellRegistration<PathCollectionViewCell, PathItem> { cell, _, item in
            cell.configure(with: item)
        }
        let listCellRegistration = UICollectionView.CellRegistration<PathListCell, PathItem> { [weak self] cell, indexPath, item in
            let preview = self?.viewModel.pathPreview(for: item.id)
            cell.configure(with: item, preview: preview)
        }
        let headerRegistration = UICollectionView.SupplementaryRegistration<HomeHeaderView>(elementKind: UICollectionView.elementKindSectionHeader) { [weak self] headerView, elementKind, indexPath in
            guard let self = self else { return }
            headerView.configure(self.dashboard())
            headerView.delegate = self
        }
        let dataSource = UICollectionViewDiffableDataSource<Section, PathItem>(collectionView: collectionView) { [weak self] collectionView, indexPath, item in
            guard let self = self else { return nil }
            switch self.currentLayoutPreference {
            case .wideGrid, .compactGrid, .grid:
                return collectionView.dequeueConfiguredReusableCell(using: gridCellRegistration, for: indexPath, item: item)
            case .list, .sidebarList:
                return collectionView.dequeueConfiguredReusableCell(using: listCellRegistration, for: indexPath, item: item)
            }
        }
        dataSource.supplementaryViewProvider = { collectionView, kind, indexPath in
            return collectionView.dequeueConfiguredReusableSupplementary(using: headerRegistration, for: indexPath)
        }
        return dataSource
    }
    private func applySnapshot() {
        var snapshot = NSDiffableDataSourceSnapshot<Section, PathItem>()
        snapshot.appendSections([.main])
        snapshot.appendItems(viewModel.pathItems)
        collectionDataSource.apply(snapshot, animatingDifferences: false)
    }
}
extension HomeViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let item = collectionDataSource.itemIdentifier(for: indexPath) else { return }
        Diagnostics.logUserAction("selectPath", parameters: [
            "pathId": item.id,
            "pathName": item.name,
            "isUnlocked": item.isUnlocked,
            "status": "\(item.status)"
        ])
        open(item)
    }

    /// Opens a path from outside the list, such as an App Store in-app event link, exactly as if
    /// its card had been tapped: unlocked paths start or resume, locked ones offer the preview.
    func openPath(withId beliefSystemId: String) {
        loadViewIfNeeded()
        navigationController?.popToRootViewController(animated: false)
        viewModel.loadData()
        guard let item = viewModel.pathItems.first(where: { $0.id == beliefSystemId }) else {
            MidgarLog.notice("Deep link names unknown path \(beliefSystemId)", category: .ui)
            return
        }
        open(item)
    }

    private func open(_ item: PathItem) {
        if item.isUnlocked {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.prepare()
            generator.impactOccurred()
            if item.status == Progress.ProgressStatus.completed || item.status == Progress.ProgressStatus.mastered {
                showCompletionOptions(for: item)
            } else {
                viewModel.selectPath(item)
            }
        } else {
            let generator = UINotificationFeedbackGenerator()
            generator.prepare()
            generator.notificationOccurred(.warning)
            showLockedPathAlert(for: item)
        }
    }
    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        guard let item = collectionDataSource.itemIdentifier(for: indexPath) else { return nil }
        guard item.isUnlocked else { return nil }
        guard let beliefSystem = viewModel.beliefSystems.first(where: { $0.id == item.id }) else { return nil }
        let progress = viewModel.userProgress[item.id]
        let preview = viewModel.pathPreview(for: item.id)
        return UIContextMenuConfiguration(
            identifier: indexPath as NSCopying,
            previewProvider: {
                return PathPreviewViewController(
                    beliefSystem: beliefSystem,
                    progress: progress,
                    pathPreview: preview
                )
            },
            actionProvider: { [weak self] suggestedActions in
                return self?.createContextMenuActions(for: item, beliefSystem: beliefSystem, progress: progress)
            }
        )
    }
    private func createContextMenuActions(for item: PathItem, beliefSystem: BeliefSystem, progress: Progress?) -> UIMenu? {
        var actions: [UIMenuElement] = []
        let primaryTitle = (progress?.earnedXP ?? 0) > 0 ? String(localized: "Continue Learning") : String(localized: "Start Path")
        let primaryAction = UIAction(
            title: primaryTitle,
            image: UIImage(systemName: "play.fill"),
            attributes: []
        ) { [weak self] _ in
            self?.viewModel.selectPath(item)
        }
        actions.append(primaryAction)
        if let user = viewModel.currentUser {
            do {
                let mistakeCount = try DatabaseManager.shared.getMistakeCount(userId: user.id, beliefSystemId: item.id)
                MidgarLog.info("Context menu mistake count", metadata: [
                    "beliefSystemId": item.id,
                    "mistakeCount": mistakeCount
                ], category: .ui)
                if mistakeCount > 0 {
                    let mistakeAction = UIAction(
                        title: String(localized: "Review Mistakes (\(mistakeCount))"),
                        image: UIImage(systemName: "exclamationmark.circle.fill"),
                        attributes: []
                    ) { [weak self] _ in
                        self?.startMistakeReview(for: item, beliefSystem: beliefSystem)
                    }
                    actions.append(mistakeAction)
                }
            } catch {
                Diagnostics.logError(error, context: "Getting mistake count for context menu", category: .ui)
            }
        }
        if let progress = progress, progress.earnedXP > 0 {
            let resetAction = UIAction(
                title: String(localized: "Reset Progress"),
                image: UIImage(systemName: "arrow.counterclockwise"),
                attributes: .destructive
            ) { [weak self] _ in
                self?.showResetProgressConfirmation(for: item, beliefSystem: beliefSystem)
            }
            actions.append(resetAction)
        }
        let shareAction = UIAction(
            title: String(localized: "Share Path"),
            image: UIImage(systemName: "square.and.arrow.up"),
            attributes: []
        ) { [weak self] _ in
            self?.sharePath(beliefSystem)
        }
        actions.append(shareAction)
        return UIMenu(title: "", children: actions)
    }
    private func showResetProgressConfirmation(for item: PathItem, beliefSystem: BeliefSystem) {
        PapyrusAlert(
            title: String(localized: "Reset Progress?"),
            message: String(localized: "This will reset all your progress for \(beliefSystem.name). You'll lose your XP and completed lessons."),
            style: .alert
        )
        .addAction(PapyrusAlert.Action(title: String(localized: "Cancel"), style: .cancel))
        .addAction(PapyrusAlert.Action(title: String(localized: "Reset"), style: .destructive) { [weak self] in
            self?.viewModel.resetProgress(for: item.id)
        })
        .present(from: self)
    }
    private func sharePath(_ beliefSystem: BeliefSystem) {
        let shareText = String(localized: "I'm learning about \(beliefSystem.name) in App of the Dead!")
        let activityVC = UIActivityViewController(
            activityItems: [shareText, AppStoreListing.url],
            applicationActivities: nil
        )
        if let popover = activityVC.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        present(activityVC, animated: true)
    }
}
extension HomeViewController {
    private func showLockedPathAlert(for item: PathItem) {
        guard let beliefSystem = viewModel.beliefSystems.first(where: { $0.id == item.id }),
              canPreviewFirstLesson(of: beliefSystem) else {
            presentLockedPathPaywall(for: item.id)
            return
        }

        PapyrusAlert(
            title: String(localized: "Preview \(beliefSystem.name)"),
            message: String(localized: "Try the first lesson free. Unlock the full path whenever you're ready."),
            style: .alert
        )
        .addAction(PapyrusAlert.Action(title: String(localized: "Start Free Lesson"), style: .default) { [weak self] in
            self?.startFirstLessonPreview(for: beliefSystem)
        })
        .addAction(PapyrusAlert.Action(title: String(localized: "See Unlock Options"), style: .default) { [weak self] in
            self?.presentLockedPathPaywall(for: item.id)
        })
        .addAction(PapyrusAlert.Action(title: String(localized: "Not Now"), style: .cancel))
        .present(from: self)
    }

    private func presentLockedPathPaywall(for beliefSystemId: String) {
        let paywall = PaywallViewController(reason: .lockedPath(beliefSystemId: beliefSystemId))
        present(paywall, animated: true)
    }

    private func canPreviewFirstLesson(of beliefSystem: BeliefSystem) -> Bool {
        guard let firstLesson = beliefSystem.lessons.first,
              let user = viewModel.currentUser else { return false }
        let progress = try? DatabaseManager.shared.getProgress(
            userId: user.id,
            beliefSystemId: beliefSystem.id,
            lessonId: firstLesson.id
        )
        return progress?.status != .completed
    }

    private func startFirstLessonPreview(for beliefSystem: BeliefSystem) {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let sceneDelegate = scene.delegate as? SceneDelegate else { return }
        let coordinator = LearningPathCoordinator(
            navigationController: navigationController ?? UINavigationController(),
            beliefSystem: beliefSystem,
            contentLoader: viewModel.contentLoader
        )
        sceneDelegate.learningPathCoordinator = coordinator
        Diagnostics.logUserAction("startFirstLessonPreview", parameters: ["beliefSystemId": beliefSystem.id])
        coordinator.startPreview()
    }
    private func showCompletionOptions(for item: PathItem) {
        guard let beliefSystem = viewModel.beliefSystems.first(where: { $0.id == item.id }),
              let progress = viewModel.userProgress[item.id] else { return }
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let sceneDelegate = scene.delegate as? SceneDelegate else { return }
        let coordinator = LearningPathCoordinator(
            navigationController: self.navigationController ?? UINavigationController(),
            beliefSystem: beliefSystem,
            contentLoader: viewModel.contentLoader
        )
        sceneDelegate.learningPathCoordinator = coordinator
        let completionVC = PathCompletionOptionsViewController(
            beliefSystem: beliefSystem,
            progress: progress,
            coordinator: coordinator
        )
        present(completionVC, animated: true)
    }
    /// Reviews what went wrong on one path, from outside Home.
    func reviewMistakes(inPath id: String) {
        loadViewIfNeeded()
        viewModel.loadData()
        guard let item = viewModel.pathItems.first(where: { $0.id == id }),
              let beliefSystem = viewModel.beliefSystems.first(where: { $0.id == id }) else { return }
        startMistakeReview(for: item, beliefSystem: beliefSystem)
    }

    private func startMistakeReview(for item: PathItem, beliefSystem: BeliefSystem) {
        guard let user = viewModel.currentUser else { return }
        do {
            let mistakes = try DatabaseManager.shared.getMistakes(userId: user.id, beliefSystemId: item.id)
            guard !mistakes.isEmpty else {
                PapyrusAlert.showSimpleAlert(
                    title: String(localized: "No Mistakes"),
                    message: String(localized: "Great job! You haven't made any mistakes in this path."),
                    from: self
                )
                return
            }
            let session = try DatabaseManager.shared.startMistakeSession(userId: user.id, beliefSystemId: item.id)
            presentMistakeReview(of: beliefSystem, mistakes: mistakes, session: session)
            MidgarLog.info("Started mistake review", metadata: [
                "beliefSystemId": item.id,
                "mistakeCount": mistakes.count
            ], category: .learning)
        } catch {
            Diagnostics.logError(error, context: "Starting mistake review", category: .learning)
            PapyrusAlert.showSimpleAlert(
                title: String(localized: "Error"),
                message: String(localized: "Unable to start mistake review. Please try again."),
                from: self
            )
        }
    }
}
extension HomeViewController {
    nonisolated enum Section {
        case main
    }
}
extension HomeViewController: HomeHeaderViewDelegate {
    /// Everything the header shows above the paths, read fresh each time it is configured.
    func dashboard() -> HomeDashboard {
        var dashboard = HomeDashboard()
        if let user = viewModel.currentUser {
            dashboard.xp = user.totalXP
            dashboard.streak = user.currentStreak
        }
        dashboard.premiumWeekDaysLeft = StoreAccess.shared.hasAllAccess ? nil : PremiumWeekPass.shared.daysLeft
        dashboard.verdict = JudgmentStore().verdict
        dashboard.showsSidebarButton = !(adaptiveContainer?.standsInColumns ?? false)
        if let omen = todayOmen() {
            dashboard.omen = omen
            dashboard.omenAnswer = omenService.answer(for: omen)
        }
        return dashboard
    }

    /// The day's omen as the sidebar tells it, with the answer once there is one.
    var omenForSidebar: AotdSidebarOutline.Omen? {
        todayOmen().map { omen in
            AotdSidebarOutline.Omen(pathName: omen.pathName, isRight: omenService.answer(for: omen).map(omen.isCorrect))
        }
    }

    /// The day's omen, chosen once a day: picking it walks every question in the app, and the header asks for it on every
    /// configure.
    private func todayOmen() -> DailyOmen? {
        let today = Calendar.autoupdatingCurrent.startOfDay(for: Date())
        if cachedOmenDay == today { return cachedOmen }
        cachedOmen = omenService.today()
        cachedOmenDay = today
        return cachedOmen
    }

    func premiumWeekTapped() {
        Diagnostics.logUserAction("premiumWeekChipTapped")
        present(PaywallViewController(reason: .generalUpgrade), animated: true)
    }

    func judgmentCardTapped(reviewing: Bool) {
        Diagnostics.logUserAction("judgmentCardTapped", parameters: ["reviewing": reviewing])
        (view.window?.windowScene?.delegate as? SceneDelegate)?.presentJudgment(reviewing: reviewing)
    }

    func dailyOmenAnswered(_ choice: String, omen: DailyOmen) {
        let firstAnswerToday = omenService.answer(for: omen) == nil
        let correct = omenService.record(choice, for: omen)
        if correct {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        viewModel.loadData()
        updateHeader()
        if correct, firstAnswerToday {
            ReviewPrompt.noteOmenReadWell(on: self)
        }
    }

    func dailyOmenPathTapped(_ pathId: String) {
        openPath(withId: pathId)
    }

    /// Brings the day's omen back into sight from anywhere: the paths return to their header, where the question waits.
    func revealDailyOmen() {
        loadViewIfNeeded()
        viewModel.loadData()
        collectionView.setContentOffset(
            CGPoint(x: 0, y: -collectionView.adjustedContentInset.top),
            animated: true
        )
        UIAccessibility.post(notification: .layoutChanged, argument: collectionView)
    }

    func sidebarButtonTapped() {
        adaptiveContainer?.toggleSidebar()
    }

    func profileButtonTapped() {
        Diagnostics.logUserAction("profileButtonTapped")
        if let tabBarController = self.tabBarController {
            tabBarController.selectedIndex = 1
        } else {
            adaptiveContainer?.selectViewController(at: 1)
        }
    }
}
extension HomeViewController {
    /// Runs a mistake review full screen; its own results close it, and the paths refresh behind it.
    func presentMistakeReview(of beliefSystem: BeliefSystem, mistakes: [Mistake], session: MistakeSession) {
        let navigation = UINavigationController()
        navigation.modalPresentationStyle = .fullScreen
        let review = MistakeReviewCoordinator(navigationController: navigation, beliefSystem: beliefSystem, mistakes: mistakes, session: session)
        guard review.hasQuestions else {
            try? DatabaseManager.shared.completeMistakeSession(sessionId: session.id, correctCount: 0, xpEarned: 0)
            PapyrusAlert.showSimpleAlert(
                title: String(localized: "No Mistakes"),
                message: String(localized: "Great job! You haven't made any mistakes in this path."),
                from: self
            )
            return
        }
        review.onFinish = { [weak self, weak navigation] _ in
            self?.mistakeReviewCoordinator = nil
            navigation?.presentingViewController?.dismiss(animated: true)
            self?.refreshAfterMistakeReview()
        }
        mistakeReviewCoordinator = review
        review.start()
        present(navigation, animated: true)
    }

    private func refreshAfterMistakeReview() {
        viewModel.loadData()
        DispatchQueue.main.async { [weak self] in
            self?.updateHeader()
        }
    }
}

extension HomeViewController: DuoSideBarHost {
    func refreshDuoSideBar() { installSideBar() }
}
