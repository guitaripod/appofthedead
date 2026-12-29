import AppOfTheDeadCore
import MidgarBoardUI
import MidgarCore
import MidgarOffers
import MidgarOffersUI
import MidgarUI
import UIKit

/// The app's sidebar, listing `AotdSidebarOutline`: over the first screen of each tab on a phone, where a swipe from the
/// leading edge or the bar button opens it, and standing in the split view's column on an iPad (`column`).
final class AotdSidebar: NSObject {
    private typealias ID = AotdSidebarOutline.Identifier

    private let sidebar: MidgarSidebar
    private weak var container: AdaptiveNavigationContainer?
    private var record: AotdSidebarRecord?
    private var isReading = false
    private var isStale = false
    private var price: String?

    init(container: AdaptiveNavigationContainer) {
        self.container = container
        sidebar = MidgarSidebar(
            host: container,
            configuration: MidgarSidebarConfiguration(
                purchaseName: String(localized: "App of the Dead Premium"), isStaged: { AotdSidebar.isStaged }))
        super.init()
        sidebar.delegate = self
    }

    /// Starts listening for the swipe and for what the sidebar lists.
    func install() {
        guard let container else { return }
        sidebar.install()
        for stack in container.sidebarStacks {
            stack.delegate = self
            offerButton(on: stack.viewControllers.first)
        }
        for change in [
            StoreManager.entitlementsUpdatedNotification, StoreManager.purchaseCompletedNotification, JudgmentStore.changedNotification,
            PremiumWeekPass.changedNotification, Notification.Name("UserDataDidUpdate"), MidgarModelRegion.didChangeNotification,
            MidgarBugBoard.didChange, MidgarOffers.didChange, UIApplication.significantTimeChangeNotification,
        ] {
            NotificationCenter.default.addObserver(self, selector: #selector(somethingChanged), name: change, object: nil)
        }
        readRecord()
        readPrice()
    }

    /// Builds the panel once the app stands on the screen, gives the first look when it is due, and reads again what a
    /// screen that just closed may have changed.
    func warm() {
        sidebar.warm()
        sidebar.peekWhenDue()
        readRecord()
    }

    /// The arrangement changed between tabs and columns: the drawer goes where the column stands, and the bars' buttons
    /// with it.
    func arrangementChanged() {
        sidebar.widthChanged()
        container?.sidebarStacks.forEach { offerButton(on: $0.viewControllers.first) }
        sidebar.warm()
    }

    /// The app is going somewhere by its own hand, such as a link, so an open panel goes at once.
    func leave() {
        sidebar.leave()
    }

    func toggle() {
        MidgarHaptics.shared.selection()
        sidebar.toggle()
    }

    /// The iPad's sidebar: the same panel, standing in the split view.
    func column() -> MidgarSidebarColumn {
        MidgarSidebarColumn(of: sidebar)
    }

    /// A launch that drives itself (the screenshot routes, the walk) never spends the first look.
    nonisolated static var isStaged: Bool {
        #if DEBUG
        DemoWorld.isActive || DemoWalk.isRequested
        #else
        false
        #endif
    }

    /// Home hides its bar on a phone and carries the button in its header instead.
    private func offerButton(on screen: UIViewController?) {
        guard let screen, !(screen is HomeViewController) else { return }
        sidebar.offerButton(on: screen)
    }

    @objc private func somethingChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.sidebar.reload()
            self?.readRecord()
        }
    }

    /// Reads the person's record off the main thread, once at a time: a change that arrives meanwhile is read right after.
    private func readRecord() {
        guard !isReading else {
            isStale = true
            return
        }
        isReading = true
        isStale = false
        Task { [weak self] in
            let read = await AotdSidebarRecord.read()
            guard let self else { return }
            isReading = false
            if read != record {
                record = read
                sidebar.reload()
            }
            if isStale { readRecord() }
        }
    }

    private func readPrice() {
        #if DEBUG
        if DemoWorld.isActive {
            price = PaywallViewModel.demoPlans.lifetime?.localizedPrice
            return
        }
        #endif
        StoreManager.shared.fetchPremiumPlans { [weak self] plans in
            guard let self, let lifetime = plans.lifetime?.localizedPrice, lifetime != price else { return }
            price = lifetime
            sidebar.reload()
        }
    }

    private var facts: AotdSidebarOutline.Facts {
        let access = StoreAccess.shared
        var facts = AotdSidebarOutline.Facts()
        facts.name = ProfileViewModel.storedDisplayName
        facts.record = record ?? AotdSidebarRecord()
        facts.verdict = JudgmentStore().verdict
        facts.omen = container?.home?.omenForSidebar
        facts.hasEverythingOpen = access.hasEverythingOpen || facts.record.ownsEverything
        facts.premiumWeekDaysLeft = access.hasAllAccess ? nil : PremiumWeekPass.shared.daysLeft
        facts.price = price
        facts.lockedPaths = Set(facts.record.paths.map(\.id).filter { !access.hasPathAccess($0) && !facts.record.owns(path: $0) })
        facts.showsOracle = GenerativeFeatureVisibility.current.showsOracle
        facts.day = Calendar.autoupdatingCurrent.ordinality(of: .day, in: .era, for: .now) ?? 0
        facts.board = MidgarBugBoard.sidebarItem()
        facts.version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        return facts
    }

    private func go(to id: String) {
        guard let container, !MidgarBugBoard.open(sidebarItem: id) else { return }
        Diagnostics.logUserAction("sidebarSelected", parameters: ["item": id])
        if let place = AotdSidebarOutline.Place.allCases.first(where: { $0.id == id }) {
            container.go(to: place)
            return
        }
        switch id {
        case ID.lesson: AotdSidebarOutline.pathToGoOn(facts).map { container.goOn(withPath: $0.id) }
        case ID.omen: container.showDailyOmenFromMenu(nil)
        case ID.judgment, ID.soul: container.showJudgmentFromMenu(nil)
        case ID.mistakes: (record?.mistakes?.pathId).map(container.reviewMistakes)
        case ID.premium, ID.premiumWeek: container.present(PaywallViewController(reason: .sidebar), animated: true)
        case _ where id.hasPrefix(ID.pathPrefix): container.openPath(String(id.dropFirst(ID.pathPrefix.count)))
        case _ where id.hasPrefix(ID.bookPrefix): container.openBook(String(id.dropFirst(ID.bookPrefix.count)))
        case _ where id.hasPrefix(ID.guidePrefix): container.openGuide(String(id.dropFirst(ID.guidePrefix.count)))
        default: MidgarLog.error("Sidebar item \(id) has nowhere to go", category: .ui)
        }
    }
}

extension AotdSidebar: MidgarSidebarDelegate {
    func sidebarContent(_ sidebar: MidgarSidebar) -> MidgarSidebarContent {
        AotdSidebarOutline.content(facts).wearingOffer()
    }

    func sidebarStandingItem(_ sidebar: MidgarSidebar) -> String? {
        container?.standingPlace.id
    }

    func sidebarFront(_ sidebar: MidgarSidebar) -> UIViewController? {
        container?.sidebarFront
    }

    func sidebarYieldsToSystem(_ sidebar: MidgarSidebar) -> Bool {
        container?.standsInColumns ?? false
    }

    func sidebar(_ sidebar: MidgarSidebar, didSelect item: MidgarSidebarItem) {
        go(to: item.id)
    }

    /// A locked path or book goes where it goes on Home and in the Library: to the path's free lesson, or its paywall.
    func sidebar(_ sidebar: MidgarSidebar, didSelectLocked item: MidgarSidebarItem) {
        go(to: item.id)
    }

    func sidebarDidSelectHeader(_ sidebar: MidgarSidebar) {
        go(to: AotdSidebarOutline.Place.profile.id)
    }

    func sidebarDidSelectFooter(_ sidebar: MidgarSidebar) {
        go(to: AotdSidebarOutline.Place.settings.id)
    }

    func sidebarCanPeek(_ sidebar: MidgarSidebar) -> Bool {
        container?.view.window?.isKeyWindow == true && record != nil
    }

    func sidebar(_ sidebar: MidgarSidebar, imageFor art: MidgarSidebarArt) async -> UIImage? {
        await AotdSidebarArt.picture(for: art)
    }
}

extension AotdSidebar: UINavigationControllerDelegate {
    func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {
        offerButton(on: viewController)
    }

    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        guard navigationController.viewControllers.first === viewController else { return }
        sidebar.peekWhenDue()
        readRecord()
    }
}
