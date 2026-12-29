#if DEBUG
import AppOfTheDeadCore
import MidgarKit
import UIKit

/// Throws every list and page of the app the way a thumb does and says how each held up. `AOTD_DEMO=home AOTD_SCROLL=1`
/// runs it over every screen, `AOTD_SCROLL=library,oracle` over those named. Each scroll view on a screen is thrown to its
/// end, back, and to its end again, so the first throw pays for first use as a person's does.
///
/// A throw is one `Scroll, <screen> <view> <throw>` line in the log: the frames, the late ones, and how long the main
/// thread was busy for each, which shows what a 120 Hz display would stumble over even on a 60 Hz one. The run ends with
/// `SCROLL BENCHMARK DONE`.
@MainActor
enum DemoScroll {
    private static let request = ProcessInfo.processInfo.environment["AOTD_SCROLL"]
    static var isRequested: Bool { request != nil }

    private static let pageSpeed: CGFloat = 3_000
    private static let shelfSpeed: CGFloat = 1_500
    private static let longestThrow: CGFloat = 7_500
    private static let settle = 1.6

    private static let routes = [
        "home", "path-map", "path-preview", "lesson", "quiz-mc", "quiz-match", "quiz-wrong", "quiz-results", "mastery-pass",
        "lesson-complete", "path-complete", "mistakes", "profile", "library", "reader", "reader-settings", "oracle",
        "oracle-deities", "settings", "reminder", "paywall", "judgment", "judgment-scene", "judgment-verdict", "sidebar",
    ]

    static func start(context: DemoContext) {
        Task { await run(context) }
    }

    private static func run(_ context: DemoContext) async {
        UIApplication.shared.isIdleTimerDisabled = true
        await pause(3)
        let named = Set((request ?? "").split(separator: ",").map(String.init))
        let fastest = context.root.view.window?.screen.maximumFramesPerSecond ?? 60
        MidgarLog.notice("Scroll benchmark at \(fastest) Hz", category: .ui)
        for route in routes where named.contains("1") || named.contains(route) {
            await leave(context)
            open(route, in: context)
            await pause(settle)
            await throwEverything(on: route, in: context)
        }
        await leave(context)
        MidgarLog.notice("SCROLL BENCHMARK DONE", category: .ui)
    }

    private static func leave(_ context: DemoContext) async {
        context.root.leaveSidebar()
        context.root.dismiss(animated: false)
        context.homeNavigation.popToRootViewController(animated: false)
        context.root.selectViewController(at: 0)
        await pause(0.5)
    }

    private static func open(_ route: String, in context: DemoContext) {
        switch route {
        case "sidebar":
            context.root.toggleSidebar()
        case "reminder":
            context.homeNavigation.pushViewController(DailyReminderViewController(), animated: false)
        case "reader-settings":
            let preferences = BookReadingPreferences.defaultPreferences(userId: "scroll", bookId: "book_norse")
            let settings = BookReaderSettingsViewController(preferences: preferences)
            settings.sheetPresentationController?.selectedDetentIdentifier = .large
            context.root.present(settings, animated: false)
        case "path-preview":
            guard let system = context.contentLoader.loadBeliefSystems().first(where: { $0.id == "norse" }) else { return }
            let preview = PathPreviewViewController(
                beliefSystem: system, progress: nil, pathPreview: context.homeViewModel.pathPreview(for: system.id))
            context.root.present(preview, animated: false)
        default:
            DemoWorld.open(route, in: context)
        }
    }

    private static func throwEverything(on route: String, in context: DemoContext) async {
        var front: UIViewController = context.root
        while let next = front.presentedViewController { front = next }
        guard let window = front.view.window else {
            MidgarLog.notice("Scroll, \(route): not on screen", category: .ui)
            return
        }
        let views = scrollViews(in: route == "sidebar" ? window : front.view).filter { route == "sidebar" || String(describing: type(of: $0)) != "MidgarSidebarList" }
        if views.isEmpty { MidgarLog.notice("Scroll, \(route): nothing to scroll", category: .ui) }
        for (place, view) in views.enumerated() where view.window != nil {
            let name = "\(route) \(type(of: view))\(views.count > 1 ? " \(place)" : "")"
            for (step, forward) in [("first", true), ("back", false), ("again", true)] {
                await ScrollThrow(view, forward: forward, speed: isSideways(view) ? shelfSpeed : pageSpeed, most: longestThrow).fly(name: "\(name) \(step)")
            }
            view.contentOffset = start(of: view)
            await pause(0.2)
        }
    }

    static func isSideways(_ view: UIScrollView) -> Bool {
        view.contentSize.height <= view.bounds.height + 1 && view.contentSize.width > view.bounds.width + 1
    }

    static func start(of view: UIScrollView) -> CGPoint {
        CGPoint(x: -view.adjustedContentInset.left, y: -view.adjustedContentInset.top)
    }

    /// Every scroll view on screen with somewhere to go, the outer ones first.
    private static func scrollViews(in root: UIView) -> [UIScrollView] {
        var found: [UIScrollView] = []
        var queue = [root]
        while !queue.isEmpty {
            let view = queue.removeFirst()
            guard !view.isHidden, view.alpha > 0 else { continue }
            if let scroll = view as? UIScrollView, scroll.isScrollEnabled, scroll.window != nil, ScrollThrow.length(of: scroll) > 40,
               scroll.convert(scroll.bounds, to: nil).intersects(scroll.window?.bounds ?? .zero) {
                found.append(scroll)
            }
            queue.append(contentsOf: view.subviews)
        }
        return found
    }

    static func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }
}

/// One throw of a scroll view at a steady pace, moved once a frame, with the main thread's busy time measured around it.
@MainActor
private final class ScrollThrow: NSObject {
    private let view: UIScrollView
    private let forward: Bool
    private let speed: CGFloat
    private let most: CGFloat
    private var tally = MidgarFrameTally()
    private var started: CFTimeInterval = 0
    private var last: CFTimeInterval = 0
    private var frame: CFTimeInterval = 0
    private var busy: [CFTimeInterval] = []
    private var woke: CFTimeInterval = 0
    private var finish: CheckedContinuation<Void, Never>?
    private var from: CGFloat = 0

    init(_ view: UIScrollView, forward: Bool, speed: CGFloat, most: CGFloat) {
        self.view = view
        self.forward = forward
        self.speed = speed
        self.most = most
    }

    static func length(of view: UIScrollView) -> CGFloat {
        let inset = view.adjustedContentInset
        return DemoScroll.isSideways(view)
            ? view.contentSize.width + inset.left + inset.right - view.bounds.width
            : view.contentSize.height + inset.top + inset.bottom - view.bounds.height
    }

    func fly(name: String) async {
        let origin = DemoScroll.start(of: view)
        from = DemoScroll.isSideways(view) ? view.contentOffset.x - origin.x : view.contentOffset.y - origin.y
        view.delegate?.scrollViewWillBeginDragging?(view)
        let observers = watchMainThread()
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = MidgarFrameRate.motion.range(on: view)
        link.add(to: .main, forMode: .common)
        await withCheckedContinuation { finish = $0 }
        link.invalidate()
        observers.forEach { CFRunLoopRemoveObserver(CFRunLoopGetMain(), $0, .commonModes) }
        let sorted = busy.sorted()
        guard !sorted.isEmpty else { return }
        let text = { (seconds: CFTimeInterval) in String(format: "%.1f", seconds * 1000) }
        let over = sorted.filter { $0 > 1.0 / 120 }.count
        let mean = sorted.reduce(0, +) / Double(max(tally.frames, 1))
        MidgarLog.notice(
            "Scroll, \(name): \(tally.frames) frames, \(tally.late) late, worst \(text(tally.worstWait)) ms | busy \(text(mean)) a frame, "
                + "p95 \(text(sorted[min(sorted.count - 1, sorted.count * 95 / 100)])), most \(text(sorted[sorted.count - 1])), \(over) over 8.3",
            category: .ui)
        await DemoScroll.pause(0.25)
    }

    /// The seconds' worth of full speed behind the view after `time`: a thumb takes a moment to reach its pace, and the
    /// processor wakes from the pause before it in that moment too.
    private static func way(after time: CFTimeInterval) -> CGFloat {
        time < pickUp ? time * time / (2 * pickUp) : time - pickUp / 2
    }

    private static let pickUp: CFTimeInterval = 0.2

    @objc private func tick(_ link: CADisplayLink) {
        if started == 0 {
            started = link.timestamp
        } else {
            tally.note(wait: link.timestamp - last, frame: link.targetTimestamp - link.timestamp)
        }
        last = link.timestamp
        let gone = Self.way(after: link.timestamp - started) * speed
        let end = forward ? min(Self.length(of: view), from + most) : 0
        let place = forward ? min(from + gone, end) : max(from - gone, end)
        let origin = DemoScroll.start(of: view)
        view.contentOffset = DemoScroll.isSideways(view) ? CGPoint(x: origin.x + place, y: view.contentOffset.y) : CGPoint(x: view.contentOffset.x, y: origin.y + place)
        guard place == end else { return }
        finish?.resume()
        finish = nil
    }

    /// Times each turn of the main run loop from its waking to its sleep, the commit to the render server included.
    private func watchMainThread() -> [CFRunLoopObserver] {
        let wake = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.afterWaiting.rawValue, true, .min) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.woke = CACurrentMediaTime() }
        }
        let sleep = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, .max) { [weak self] _, _ in
            MainActor.assumeIsolated {
                guard let self, self.woke > 0 else { return }
                self.busy.append(CACurrentMediaTime() - self.woke)
                self.woke = 0
            }
        }
        let observers = [wake, sleep].compactMap { $0 }
        observers.forEach { CFRunLoopAddObserver(CFRunLoopGetMain(), $0, .commonModes) }
        return observers
    }
}
#endif
