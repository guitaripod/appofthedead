import MidgarCore
import QuartzCore
import UIKit

/// The first seconds of a new soul's first launch: night over the Styx, Charon's lantern crossing toward the viewer,
/// then the app's name in the lantern's glow. It hands over to the first-run Judgment by itself, or at a tap once the
/// name is up. The words are timed against the stage's own clock, from the moment the crossing sets off.
final class OpeningViewController: UIViewController {
    private let stage = OpeningStageView()
    private let titleLabel = UILabel()
    private let taglineLabel = UILabel()
    private let onFinished: () -> Void
    private var finished = false
    private var handOverTask: Task<Void, Never>?
    private var acceptsTap = false

    /// How long the name holds over the glow before the opening hands over by itself.
    private static let holdBeforeHandOver: Double = 1.7

    init(onFinished: @escaping () -> Void) {
        self.onFinished = onFinished
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        stage.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stage)

        titleLabel.text = String(localized: "App of the Dead")
        titleLabel.font = PapyrusDesignSystem.Typography.serif(40, weight: .bold, textStyle: .largeTitle)
        titleLabel.textColor = PapyrusDesignSystem.Colors.Core.goldLeaf
        titleLabel.textAlignment = .center
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.6
        titleLabel.accessibilityTraits = .header
        taglineLabel.text = String(localized: "What every culture believes comes after")
        taglineLabel.font = PapyrusDesignSystem.Typography.sans(17, weight: .regular, textStyle: .body)
        taglineLabel.textColor = UIColor(red: 0.95, green: 0.92, blue: 0.85, alpha: 0.82)
        taglineLabel.textAlignment = .center
        taglineLabel.numberOfLines = 0

        let words = UIStackView(arrangedSubviews: [titleLabel, taglineLabel])
        words.axis = .vertical
        words.alignment = .center
        words.spacing = 10
        words.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(words)
        NSLayoutConstraint.activate([
            stage.topAnchor.constraint(equalTo: view.topAnchor),
            stage.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stage.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stage.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            words.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            words.bottomAnchor.constraint(equalTo: view.centerYAnchor, constant: -view.bounds.height * 0.02),
            words.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 24),
            words.trailingAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -24),
            words.widthAnchor.constraint(lessThanOrEqualToConstant: 620),
        ])
        [titleLabel, taglineLabel].forEach { $0.layer.opacity = 0 }
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        view.accessibilityViewIsModal = true

        stage.onSetOff = { [weak self] hostTime in self?.scheduleWords(after: hostTime) }
        if !stage.canDraw {
            scheduleWords(after: CACurrentMediaTime() - OpeningTimeline.titleAfter + 0.3)
        }
        MidgarLog.info("Opening shown", category: .ui)
    }

    /// Brings the words in at their moments after the crossing set off, then hands over once they have been read.
    private func scheduleWords(after setOff: CFTimeInterval) {
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        let titleAt = setOff + (reduceMotion ? 0.5 : OpeningTimeline.titleAfter)
        reveal(titleLabel, at: titleAt, duration: 0.9, rise: 10)
        reveal(taglineLabel, at: titleAt + 0.35, duration: 0.9, rise: 6)
        let wait = max(titleAt - CACurrentMediaTime(), 0)
        handOverTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait + 0.4))
            guard !Task.isCancelled, let self else { return }
            self.acceptsTap = true
            UIAccessibility.post(notification: .screenChanged, argument: self.titleLabel)
            try? await Task.sleep(for: .seconds(Self.holdBeforeHandOver))
            guard !Task.isCancelled, !self.stage.isHeld else { return }
            self.finish()
        }
    }

    /// Fades `label` in and up at host time `moment`, at the screen's fastest rate: an animation that names no rate
    /// drags a ProMotion display to 80 while it runs, under the stage as well.
    private func reveal(_ label: UILabel, at moment: CFTimeInterval, duration: CFTimeInterval, rise: CGFloat) {
        let begin = max(moment, CACurrentMediaTime())
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        let lift = CABasicAnimation(keyPath: "transform.translation.y")
        lift.fromValue = rise
        lift.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [fade, lift]
        group.duration = duration
        group.beginTime = begin
        group.fillMode = .backwards
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.preferredFrameRateRange = Self.fullRate(for: view)
        label.layer.opacity = 1
        label.layer.add(group, forKey: "reveal")
    }

    /// What the words animate at before the view has a scene to ask. The opening is drawn in a window of its own by the
    /// time the words arrive, so this only covers the first frames.
    private static let unresolvedRate = 60

    static func fullRate(for view: UIView) -> CAFrameRateRange {
        let rate = Float(view.window?.windowScene?.screen.maximumFramesPerSecond ?? Self.unresolvedRate)
        return CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
    }

    @objc private func tapped() {
        guard acceptsTap else { return }
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        handOverTask?.cancel()
        onFinished()
    }

    /// Stops the stage's frames once the opening has faded away.
    func stopStage() {
        stage.stop()
    }
}
