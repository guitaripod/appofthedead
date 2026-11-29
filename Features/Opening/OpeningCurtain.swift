import MidgarCore
import QuartzCore
import UIKit

/// Whether a launch opens on the Metal opening: only a new soul's first launch, the one that opens on the
/// Judgment, and never a screenshot or demo route. In DEBUG, `AOTD_OPENING=1` shows it on any launch and
/// `AOTD_OPENING=0` never.
nonisolated enum OpeningPolicy {
    static func shouldShow(firstRun: Bool, demoRoute: Bool, environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        #if DEBUG
        if let forced = environment["AOTD_OPENING"] { return forced == "1" }
        #endif
        return firstRun && !demoRoute
    }
}

/// The opening's own window, above the app's. It is raised before the app's window is built, so its first frame goes
/// to the screen while the app builds itself underneath, and it fades away over the Judgment the app put there.
final class OpeningCurtain {
    private let window: UIWindow
    private let controller: OpeningViewController
    private var onLifted: (() -> Void)?

    private static let fadeDuration: CFTimeInterval = 0.6

    init(windowScene: UIWindowScene, onLifted: @escaping () -> Void) {
        window = UIWindow(windowScene: windowScene)
        window.windowLevel = .normal + 1
        window.overrideUserInterfaceStyle = .dark
        window.backgroundColor = .black
        self.onLifted = onLifted
        var lift: (() -> Void)?
        controller = OpeningViewController { lift?() }
        lift = { [weak self] in self?.lift() }
        window.rootViewController = controller
    }

    func raise() {
        window.isHidden = false
        MidgarLog.info("Opening curtain raised", category: .ui)
    }

    /// Takes the curtain a hair short of opaque once the app beneath is built, while the stars only drift, so the screen
    /// composites the Judgment from then on: under a fully opaque curtain it was first rendered when the fade began,
    /// and that frame came late.
    func letTheAppShowThrough() {
        window.layer.opacity = Self.nearlyOpaque
    }

    private static let nearlyOpaque: Float = 0.996

    /// Fades the curtain out at the screen's fastest rate, then takes it away and stops the stage.
    private func lift() {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = Self.nearlyOpaque
        fade.toValue = 0
        fade.duration = Self.fadeDuration
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        fade.preferredFrameRateRange = OpeningViewController.fullRate(for: controller.view)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [self] in
            controller.stopStage()
            window.isHidden = true
            window.rootViewController = nil
            MidgarLog.info("Opening curtain lifted", category: .ui)
            onLifted?()
            onLifted = nil
        }
        window.layer.opacity = 0
        window.layer.add(fade, forKey: "lift")
        CATransaction.commit()
    }
}
