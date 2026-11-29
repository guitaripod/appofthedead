import Metal
import MidgarCore
import QuartzCore
import UIKit

/// The opening's Metal surface: a CAMetalLayer whose frames `OpeningStageLoop` draws off the main thread.
final class OpeningStageView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }

    private var renderer: OpeningRenderer?
    private var loop: OpeningStageLoop?
    private var lifecycle: [NSObjectProtocol] = []
    private var watchdog: Task<Void, Never>?
    /// Called on the main thread with the host time at which the crossing set off.
    var onSetOff: ((CFTimeInterval) -> Void)?

    private static let patienceForAFirstFrame: Duration = .milliseconds(600)

    init() {
        super.init(frame: .zero)
        isOpaque = true
        backgroundColor = .black
        isUserInteractionEnabled = false
        configureLayer()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var metalLayer: CAMetalLayer? { layer as? CAMetalLayer }

    /// Whether Metal is there to draw; without it the caller shows the words over plain night.
    var canDraw: Bool { renderer != nil }

    /// Whether the stage holds one moment still for a look at it, so the opening stays up.
    var isHeld: Bool { loop?.isHeld ?? false }

    private func configureLayer() {
        guard let metalLayer, let device = MTLCreateSystemDefaultDevice() else {
            MidgarLog.error("Opening stage has no Metal device", category: .ui)
            return
        }
        metalLayer.device = device
        metalLayer.framebufferOnly = true
        metalLayer.isOpaque = true
        metalLayer.pixelFormat = .bgra8Unorm
        do {
            let began = CACurrentMediaTime()
            renderer = try OpeningRenderer(device: device, pixelFormat: metalLayer.pixelFormat)
            MidgarLog.info("Opening stage renderer ready in \(Int((CACurrentMediaTime() - began) * 1000)) ms", category: .ui)
        } catch {
            MidgarLog.error("Opening stage could not start: \(error)", category: .ui)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stop()
        } else {
            start()
            fitDrawableToScreen()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fitDrawableToScreen()
    }

    /// Sizes the drawable in the screen's own pixels, read from the screen because a view laid out before it joins a
    /// window has no display scale yet and a drawable sized then stays at one pixel a point.
    private func fitDrawableToScreen() {
        guard let metalLayer else { return }
        let scale = window?.screen.scale ?? (traitCollection.displayScale > 0 ? traitCollection.displayScale : 1)
        metalLayer.contentsScale = scale
        let area = bounds.isEmpty ? (window?.bounds ?? bounds) : bounds
        let size = CGSize(width: max((area.width * scale).rounded(), 1), height: max((area.height * scale).rounded(), 1))
        if let loop {
            loop.resize(to: size)
        } else {
            metalLayer.drawableSize = size
        }
    }

    private func start() {
        guard loop == nil, let renderer, let metalLayer else { return }
        let fastest = Float(window?.windowScene?.screen.maximumFramesPerSecond ?? 60)
        let loop = OpeningStageLoop(
            renderer: renderer,
            layer: metalLayer,
            fastestRate: fastest,
            reduceMotion: UIAccessibility.isReduceMotionEnabled
        ) { [weak self] hostTime in
            DispatchQueue.main.async { self?.onSetOff?(hostTime) }
        }
        self.loop = loop
        let center = NotificationCenter.default
        lifecycle = [
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak loop] _ in loop?.setPaused(true) },
            center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak loop] _ in loop?.setPaused(false) },
        ]
        loop.start()
        watchdog = Task { [weak loop] in
            try? await Task.sleep(for: Self.patienceForAFirstFrame)
            guard !Task.isCancelled, let loop, !loop.hasDrawn else { return }
            loop.fallBackToPlainLink()
        }
    }

    func stop() {
        watchdog?.cancel()
        watchdog = nil
        lifecycle.forEach(NotificationCenter.default.removeObserver)
        lifecycle = []
        loop?.stop()
        loop = nil
    }
}
