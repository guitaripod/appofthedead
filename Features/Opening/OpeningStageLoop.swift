import Metal
import MidgarCore
import QuartzCore
import UIKit

/// Draws the opening's frames on a thread of its own. The opening is on screen while the app builds itself
/// underneath on the main thread, and frames driven from there would miss every one that work takes.
///
/// The frames come from a `CAMetalDisplayLink`, which hands each its drawable and holds a ProMotion display at 120;
/// a plain display link on the same thread still ran at 60 and 80 for stretches in Solar Beam's opening. Should it
/// never deliver a frame, the view falls back to a plain display link that asks the layer for drawables.
///
/// It asks for one rate and never a range, because a range settles a ProMotion iPhone on 80 as soon as anything
/// animates over the layer, and it keeps the display's fastest rate to the end: the opening lasts a few seconds, and
/// a resting 60 under the hand-over's fade let frames slip on the iPhone Air.
nonisolated final class OpeningStageLoop: NSObject, CAMetalDisplayLinkDelegate, @unchecked Sendable {
    private let renderer: OpeningRenderer
    private let layer: CAMetalLayer
    private let fastestRate: Float
    private let lock = NSLock()
    private let layerLock = NSLock()
    private var timeline: OpeningTimeline
    private var began: CFTimeInterval?
    private var isResting = false
    private var pacing = OpeningPacing()
    private var drewFirstFrame = false
    private var metalLink: CAMetalDisplayLink?
    private var plainLink: CADisplayLink?
    private var thread: Thread?
    private let onSetOff: @Sendable (CFTimeInterval) -> Void
    /// A moment the stage holds still at, for looking at one frame of it (`AOTD_OPENING_AT=<seconds>`, DEBUG).
    private let heldAt: Double?

    /// How many frames in a row must arrive on time before the display counts as having reached its rate.
    private static let steadyFrames = 8

    /// - Parameters:
    ///   - fastestRate: the most frames a second the screen can show, 120 on a ProMotion display.
    ///   - onSetOff: called once, off the main thread, with the host time at which the crossing set off, so the
    ///     words can be timed against the stage's own clock.
    init(renderer: OpeningRenderer, layer: CAMetalLayer, fastestRate: Float, reduceMotion: Bool, onSetOff: @escaping @Sendable (CFTimeInterval) -> Void) {
        self.renderer = renderer
        self.layer = layer
        self.fastestRate = max(fastestRate, 60)
        self.onSetOff = onSetOff
        timeline = OpeningTimeline(reduceMotion: reduceMotion)
        heldAt = Self.heldMoment()
        if heldAt != nil { timeline.setOffAt = OpeningTimeline.shortestDrift }
    }

    private static func heldMoment() -> Double? {
        #if DEBUG
        ProcessInfo.processInfo.environment["AOTD_OPENING_AT"].flatMap(Double.init)
        #else
        nil
        #endif
    }

    /// Whether the stage holds one moment still, so the opening must not hand over by itself.
    var isHeld: Bool { heldAt != nil }

    func start() {
        guard thread == nil else { return }
        let thread = Thread { [self] in
            let link = CAMetalDisplayLink(metalLayer: layer)
            link.delegate = self
            link.preferredFrameLatency = 2
            link.preferredFrameRateRange = Self.single(fastestRate)
            link.add(to: .current, forMode: .default)
            lock.withLock { metalLink = link }
            while RunLoop.current.run(mode: .default, before: .distantFuture) {}
        }
        thread.name = "cc.midgarcorp.aotd.opening"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
        MidgarLog.info("Opening stage started at \(Int(fastestRate)) Hz reduceMotion=\(timeline.reduceMotion)", category: .ui)
    }

    var hasDrawn: Bool {
        lock.withLock { drewFirstFrame }
    }

    func fallBackToPlainLink() {
        guard let thread else { return }
        perform(#selector(fallBackOnThread), on: thread, with: nil, waitUntilDone: false)
    }

    func stop() {
        guard let thread else { return }
        self.thread = nil
        perform(#selector(endOnThread), on: thread, with: nil, waitUntilDone: false)
    }

    func setPaused(_ paused: Bool) {
        guard let thread else { return }
        perform(#selector(pauseOnThread(_:)), on: thread, with: NSNumber(value: paused), waitUntilDone: false)
    }

    func resize(to size: CGSize) {
        layerLock.withLock { layer.drawableSize = size }
    }

    private static func single(_ rate: Float) -> CAFrameRateRange {
        CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
    }

    private var askedRate: Float { fastestRate }

    @objc private func endOnThread() {
        lock.withLock {
            MidgarLog.info("Opening stage stopped \(isResting ? "at rest" : "in flight"): \(pacing.summary(rate: Double(askedRate)))", category: .ui)
            if !pacing.lateDetail.isEmpty {
                MidgarLog.info("Opening stage late frames before it stopped: \(pacing.lateDetail.joined(separator: " "))", category: .ui)
            }
            metalLink?.invalidate()
            metalLink = nil
            plainLink?.invalidate()
            plainLink = nil
        }
    }

    @objc private func pauseOnThread(_ paused: NSNumber) {
        lock.withLock {
            metalLink?.isPaused = paused.boolValue
            plainLink?.isPaused = paused.boolValue
            pacing.restart()
        }
    }

    @objc private func fallBackOnThread() {
        lock.withLock {
            guard !drewFirstFrame, plainLink == nil else { return }
            metalLink?.invalidate()
            metalLink = nil
            let link = CADisplayLink(target: self, selector: #selector(plainLinkFired(_:)))
            link.preferredFrameRateRange = Self.single(askedRate)
            link.add(to: .current, forMode: .default)
            plainLink = link
            MidgarLog.notice("Opening stage fell back to a plain display link", category: .ui)
        }
    }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        autoreleasepool {
            draw(to: update.drawable, shownAt: update.targetPresentationTimestamp)
        }
    }

    @objc private func plainLinkFired(_ link: CADisplayLink) {
        autoreleasepool {
            guard let drawable = layerLock.withLock({ layer.nextDrawable() }) else { return }
            draw(to: drawable, shownAt: link.targetTimestamp)
        }
    }

    /// Draws the frame that will be on screen at `shownAt`, inside a pool of its own, because nothing else on this
    /// thread empties one and a drawable a pool still holds cannot be handed out again.
    private func draw(to drawable: CAMetalDrawable, shownAt: CFTimeInterval) {
        lock.withLock {
            if began == nil { began = shownAt }
            let now = heldAt ?? max(shownAt - (began ?? shownAt), 0)
            if let heldAt, !drewFirstFrame {
                onSetOff(shownAt - (heldAt - OpeningTimeline.shortestDrift))
            }
            setOffIfReady(at: now, hostTime: shownAt)
            settleRate(resting: timeline.isAtRest(at: now))
            renderer.render(frame: timeline.frame(at: now), to: drawable.texture) { $0.present(drawable) }
            pacing.note(timestamp: shownAt, rate: Double(askedRate))
            guard !drewFirstFrame else { return }
            drewFirstFrame = true
            MidgarLog.info("Opening stage first frame \(drawable.texture.width)x\(drawable.texture.height)", category: .ui)
        }
    }

    /// Sets the crossing off once the display delivers frames evenly after its settling, or when the stars have
    /// drifted long enough. Called with the lock held.
    private func setOffIfReady(at now: Double, hostTime: CFTimeInterval) {
        guard timeline.setOffAt == nil || (timeline.reduceMotion && !drewFirstFrame) else { return }
        if timeline.reduceMotion {
            onSetOff(hostTime)
            return
        }
        let steady = now >= OpeningTimeline.shortestDrift && pacing.onTimeRun >= Self.steadyFrames
        guard steady || now >= OpeningTimeline.longestDrift else { return }
        timeline.setOffAt = now
        MidgarLog.info("Opening stage set off after \(String(format: "%.2f", now)) s of drift: \(pacing.summary(rate: Double(askedRate)))", category: .ui)
        if !pacing.lateDetail.isEmpty {
            MidgarLog.info("Opening stage late frames in the drift: \(pacing.lateDetail.joined(separator: " "))", category: .ui)
        }
        pacing.restart()
        onSetOff(hostTime)
    }

    /// Logs how the crossing was paced when it comes to rest and starts a new count for the rest. Called with the lock
    /// held.
    private func settleRate(resting: Bool) {
        guard resting != isResting else { return }
        let stretch = isResting ? "at rest" : "in flight"
        MidgarLog.info("Opening stage \(stretch): \(pacing.summary(rate: Double(askedRate)))", category: .ui)
        if !isResting, !pacing.lateDetail.isEmpty {
            MidgarLog.info("Opening stage late frames in flight: \(pacing.lateDetail.joined(separator: " "))", category: .ui)
        }
        isResting = resting
        metalLink?.preferredFrameRateRange = Self.single(askedRate)
        plainLink?.preferredFrameRateRange = Self.single(askedRate)
        pacing.restart()
    }
}
