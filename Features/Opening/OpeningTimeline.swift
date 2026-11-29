import Foundation

/// The opening, frame by frame, from the time alone: the night fades up, the stars drift while the display settles,
/// then Charon's lantern crosses the Styx toward the viewer, embers rise from it, its glow blooms, and the words
/// arrive over it. Nothing moves fast before the display has settled on its rate, about 0.6 s after an app's first
/// frame, so the crossing sets off only once `setOffAt` is known.
nonisolated struct OpeningTimeline: Equatable, Sendable {
    /// What one frame shows, each part from 0 (not yet) to 1 (all of it).
    struct Frame: Equatable, Sendable {
        var sky: Float
        var approach: Float
        var lantern: Float
        var bloom: Float
        var embers: Float
        var drift: Float
    }

    /// The display steps through rates for about 0.6 s after an app's first frame; nothing fast shows before this.
    static let shortestDrift: Double = 0.75
    /// The crossing sets off by then even on a display that never seemed to settle.
    static let longestDrift: Double = 1.5
    /// How long the crossing takes once it sets off.
    static let crossing: Double = 2.6
    /// When the words arrive and when the button follows, after the crossing sets off.
    static let titleAfter: Double = 1.9
    static let buttonAfter: Double = 2.7

    let reduceMotion: Bool
    /// When the crossing set off, in seconds from the first frame; nil while the stars only drift.
    var setOffAt: Double?

    init(reduceMotion: Bool) {
        self.reduceMotion = reduceMotion
        setOffAt = reduceMotion ? 0 : nil
    }

    func frame(at time: Double) -> Frame {
        let sky = Self.ease(time / (reduceMotion ? 0.6 : 0.9))
        guard let setOffAt else {
            return Frame(sky: sky, approach: 0, lantern: 0, bloom: 0, embers: 0, drift: Float(time))
        }
        if reduceMotion {
            return Frame(sky: sky, approach: 1, lantern: sky, bloom: sky, embers: 0, drift: 0)
        }
        let since = time - setOffAt
        return Frame(
            sky: sky,
            approach: Self.ease(since / Self.crossing),
            lantern: Self.ease(since / 0.7),
            bloom: Self.ease((since - 1.5) / 1.3),
            embers: Self.ease((since - 0.3) / 1.4),
            drift: Float(time)
        )
    }

    /// Whether only the slow parts are left (drifting stars, rising embers, the water), which a slower rate shows
    /// as well as the fastest.
    func isAtRest(at time: Double) -> Bool {
        guard let setOffAt else { return false }
        return reduceMotion || time - setOffAt >= Self.crossing + 0.4
    }

    /// Smoothstep over 0...1, clamped.
    static func ease(_ value: Double) -> Float {
        let x = min(max(value, 0), 1)
        return Float(x * x * (3 - 2 * x))
    }
}

/// How evenly the opening's frames reached the screen, counted from the display link's own timestamps, so a run on
/// a real device says whether it held the display's rate.
nonisolated struct OpeningPacing: Equatable, Sendable {
    private(set) var frames = 0
    /// Frames that followed the one before by more than a frame and a quarter at the rate asked for.
    private(set) var lateFrames = 0
    private(set) var longestGap: Double = 0
    private(set) var seconds: Double = 0
    /// How many frames in a row, up to the latest, arrived on time.
    private(set) var onTimeRun = 0
    /// The first late frames as moment and gap in milliseconds.
    private(set) var lateDetail: [String] = []
    private var last: Double?

    mutating func note(timestamp: Double, rate: Double) {
        defer { last = timestamp }
        frames += 1
        guard let last, rate > 0 else { return }
        let gap = timestamp - last
        seconds += gap
        longestGap = max(longestGap, gap)
        guard gap > 1.25 / rate else {
            onTimeRun += 1
            return
        }
        onTimeRun = 0
        lateFrames += 1
        if lateDetail.count < 24 { lateDetail.append(String(format: "%.2f:%.1f", seconds, gap * 1000)) }
    }

    mutating func restart() {
        self = OpeningPacing()
    }

    var framesPerSecond: Double {
        seconds > 0 ? Double(frames - 1) / seconds : 0
    }

    func summary(rate: Double) -> String {
        String(
            format: "%.1f fps of %.0f asked, %d frames in %.2f s, %d late, longest gap %.1f ms",
            framesPerSecond, rate, frames, seconds, lateFrames, longestGap * 1000
        )
    }
}
