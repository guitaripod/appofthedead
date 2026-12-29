import UIKit
import MidgarCore
import AppOfTheDeadCore

/// A tradition as a winding path of lessons under its glow, ending at the mastery crown. Done lessons replay, the next
/// one glows, the ones ahead wait.
final class PathMapViewController: UIViewController {

    private let viewModel: PathMapViewModel
    var onLessonSelected: ((Int) -> Void)?
    var onMasteryTest: (() -> Void)?
    var onClose: (() -> Void)?

    private let backdrop = UnderworldBackdropView(seed: 29)
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let summaryLabel = UILabel()
    private lazy var canvas = PathMapCanvasView(accent: accent)
    private let barTitle = UILabel()
    private var hasScrolledToFocus = false

    private var accent: UIColor {
        PapyrusDesignSystem.Colors.tradition(viewModel.beliefSystem.color)
    }

    init(viewModel: PathMapViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PapyrusDesignSystem.Colors.Core.night
        backdrop.glowColor = accent
        backdrop.glowCenter = CGPoint(x: 0.5, y: -0.05)
        backdrop.glowIntensity = 0.3
        backdrop.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(backdrop)
        let close = UIBarButtonItem(title: String(localized: "Close"), image: UIImage(systemName: "xmark"), target: self, action: #selector(closeTapped))
        close.tintColor = PapyrusDesignSystem.Colors.Dynamic.secondaryText
        navigationItem.leftBarButtonItem = close
        barTitle.text = viewModel.beliefSystem.name
        barTitle.font = PapyrusDesignSystem.Typography.barTitle
        barTitle.textColor = PapyrusDesignSystem.Colors.Dynamic.primaryText
        barTitle.alpha = 0
        navigationItem.titleView = barTitle
        setupLayout()
        canvas.onSelectLesson = { [weak self] index in self?.selectLesson(index) }
        canvas.onSelectCrown = { [weak self] in self?.selectCrown() }
        render()
        installSideBar()
    }

    /// The foot of the vertical bar: the next lesson and the crown, the two things a path is walked for.
    private func installSideBar() {
        var items: [UIBarButtonItem] = []
        if viewModel.focusIndex != nil {
            items.append(DuoSideBar.item(String(localized: "Continue"), symbol: "play.fill", target: self, action: #selector(continueFromSideBar), keeping: true))
            items.append(DuoSideBar.item(String(localized: "Mastery"), symbol: "crown.fill", target: self, action: #selector(masteryFromSideBar), keeping: true))
        } else {
            items.append(DuoSideBar.item(String(localized: "Mastery"), symbol: "crown.fill", target: self, action: #selector(masteryFromSideBar), keeping: true))
            items.append(DuoSideBar.item(String(localized: "Review"), symbol: "arrow.uturn.backward", target: self, action: #selector(reviewLastFromSideBar)))
        }
        DuoSideBar.install(items, on: self)
    }

    @objc private func continueFromSideBar() {
        guard let focus = viewModel.focusIndex else { return }
        selectLesson(focus)
    }

    @objc private func masteryFromSideBar() {
        selectCrown()
    }

    /// A finished path still lets the last lesson be read again from the bar.
    @objc private func reviewLastFromSideBar() {
        guard let last = viewModel.nodes.last else { return }
        selectLesson(last.index)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        MidgarSignals.noteScreen("path_map")
        installSideBar()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        viewModel.reload()
        render()
        installSideBar()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard !hasScrolledToFocus, canvas.bounds.height > 0 else { return }
        hasScrolledToFocus = true
        scrollToFocus(animated: false)
    }

    private func setupLayout() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .always
        scrollView.delegate = self
        if #available(iOS 26.0, *) { scrollView.topEdgeEffect.style = .soft }
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        let glyph = GlowingGlyphView(symbol: viewModel.beliefSystem.icon, color: accent, diameter: 84, pointSize: 34)
        let title = makeSerifLabel(viewModel.beliefSystem.name, size: 32, weight: .bold)
        title.accessibilityTraits = .header
        let description = makeBodyLabel(viewModel.beliefSystem.description, size: 15)
        summaryLabel.font = PapyrusDesignSystem.Typography.sans(13, weight: .semibold, textStyle: .footnote)
        summaryLabel.adjustsFontForContentSizeCategory = true
        summaryLabel.textColor = accent
        summaryLabel.textAlignment = .center
        [glyph, title, description, summaryLabel, canvas].forEach(stack.addArrangedSubview)
        stack.setCustomSpacing(18, after: glyph)
        stack.setCustomSpacing(12, after: description)
        stack.setCustomSpacing(20, after: summaryLabel)

        let preferredWidth = stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -40)
        preferredWidth.priority = .init(999)
        NSLayoutConstraint.activate([
            backdrop.topAnchor.constraint(equalTo: view.topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            backdrop.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -120),
            stack.centerXAnchor.constraint(equalTo: scrollView.frameLayoutGuide.centerXAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 520),
            stack.widthAnchor.constraint(lessThanOrEqualTo: scrollView.frameLayoutGuide.widthAnchor, constant: -40),
            preferredWidth,
        ])
    }

    private func render() {
        summaryLabel.text = viewModel.summary
        canvas.configure(nodes: viewModel.nodes, crown: viewModel.crown)
    }

    /// Brings the next lesson into view when it sits below the fold; a path that has barely begun keeps its header.
    private func scrollToFocus(animated: Bool) {
        guard let frame = canvas.focusFrame() else { return }
        let target = canvas.convert(frame, to: scrollView)
        let visibleHeight = scrollView.bounds.height - scrollView.adjustedContentInset.top - scrollView.adjustedContentInset.bottom
        guard target.maxY > scrollView.adjustedContentInset.top + visibleHeight * 0.8 else { return }
        let lowest = scrollView.contentSize.height - scrollView.bounds.height + scrollView.adjustedContentInset.bottom
        let offset = min(target.midY - scrollView.bounds.height * 0.45, lowest)
        scrollView.setContentOffset(CGPoint(x: 0, y: max(-scrollView.adjustedContentInset.top, offset)), animated: animated)
    }

    private func selectLesson(_ index: Int) {
        guard let node = viewModel.nodes.first(where: { $0.index == index }) else { return }
        guard viewModel.canOpen(node) else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            canvas.shake(lessonAt: index)
            return
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        Diagnostics.logUserAction("pathMapLessonOpened", parameters: ["pathId": viewModel.beliefSystem.id, "lesson": index], category: .learning)
        onLessonSelected?(index)
    }

    private func selectCrown() {
        switch viewModel.crown {
        case .sealed(let left):
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            PapyrusAlert.showSimpleAlert(
                title: String(localized: "The crown is sealed"),
                message: String(localized: "Finish \(left) more lessons to face the mastery test."),
                from: self
            )
        case .ready, .mastered:
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            onMasteryTest?()
        }
    }

    @objc private func closeTapped() {
        onClose?()
    }
}

extension PathMapViewController: UIScrollViewDelegate {
    /// Names the path in the bar as its heading scrolls away under it.
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let heading = canvas.frame.minY + stack.frame.minY - scrollView.adjustedContentInset.top
        barTitle.alpha = min(max((scrollView.contentOffset.y - heading) / 24 + 1, 0), 1)
    }
}

/// The winding path itself: a dotted trail through the lesson nodes, lit up to the next lesson, and the crown at the
/// end. Each stop's words stand beside it, on the side the trail leaves open.
final class PathMapCanvasView: UIView {
    var onSelectLesson: ((Int) -> Void)?
    var onSelectCrown: (() -> Void)?

    private let accent: UIColor
    private let trailLayer = CAShapeLayer()
    private let litTrailLayer = CAShapeLayer()
    private var nodeViews: [PathMapNodeView] = []
    private var crownView: PathMapNodeView?
    private var nodes: [PathMapViewModel.Node] = []
    private var crown: PathMapViewModel.CrownState?
    private static let minimumSpacing: CGFloat = 128
    private static let topInset: CGFloat = 56
    private static let widestText: CGFloat = 260
    private var spacing = minimumSpacing

    init(accent: UIColor) {
        self.accent = accent
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        trailLayer.strokeColor = UIColor.white.withAlphaComponent(0.18).cgColor
        trailLayer.fillColor = UIColor.clear.cgColor
        trailLayer.lineWidth = 5
        trailLayer.lineDashPattern = [0.01, 13]
        trailLayer.lineCap = .round
        litTrailLayer.strokeColor = accent.withAlphaComponent(0.7).cgColor
        litTrailLayer.fillColor = UIColor.clear.cgColor
        litTrailLayer.lineWidth = 5
        litTrailLayer.lineCap = .round
        layer.addSublayer(trailLayer)
        layer.addSublayer(litTrailLayer)
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (canvas: PathMapCanvasView, _: UITraitCollection) in
            canvas.setNeedsLayout()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: Self.topInset + CGFloat(nodes.count) * spacing + Self.topInset)
    }

    func configure(nodes: [PathMapViewModel.Node], crown: PathMapViewModel.CrownState) {
        guard nodes != self.nodes || crown != self.crown else { return }
        self.nodes = nodes
        self.crown = crown
        nodeViews.forEach { $0.removeFromSuperview() }
        crownView?.removeFromSuperview()
        nodeViews = nodes.map { node in
            let view = PathMapNodeView(lesson: node, accent: accent)
            view.addAction(UIAction { [weak self] _ in self?.onSelectLesson?(node.index) }, for: .touchUpInside)
            addSubview(view)
            return view
        }
        let crownNode = PathMapNodeView(crown: crown, accent: accent)
        crownNode.addAction(UIAction { [weak self] _ in self?.onSelectCrown?() }, for: .touchUpInside)
        addSubview(crownNode)
        crownView = crownNode
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0 else { return }
        let stops = nodeViews + [crownView].compactMap(\.self)
        let places = stops.indices.map(across)
        fit(stops, at: places)
        let points = places.enumerated().map { CGPoint(x: $1, y: Self.topInset + CGFloat($0) * spacing) }
        for (view, point) in zip(stops, points) {
            view.frame.origin = CGPoint(x: point.x - view.nodeCenter.x, y: point.y - view.nodeCenter.y)
        }
        let done = nodes.lastIndex { $0.state == .completed }.map { $0 + 2 } ?? 1
        trailLayer.path = trail(through: Array(points.dropFirst(max(done - 1, 0)))).cgPath
        litTrailLayer.path = trail(through: Array(points.prefix(done))).cgPath
    }

    /// Gives every stop's words the room beside it and spaces the rows so the tallest of them never touch.
    private func fit(_ stops: [PathMapNodeView], at places: [CGFloat]) {
        let reach = PathMapNodeView.diameter / 2 + PathMapNodeView.gap
        for (view, x) in zip(stops, places) {
            let isLeading = x <= bounds.midX
            let room = isLeading ? bounds.width - x - reach : x - reach
            view.fit(textAfterNode: isLeading, width: min(room, Self.widestText))
        }
        let wanted = max(Self.minimumSpacing, (stops.map(\.bounds.height).max() ?? 0) + 34)
        guard abs(wanted - spacing) > 0.5 else { return }
        spacing = wanted
        invalidateIntrinsicContentSize()
    }

    /// Where a stop stands across the canvas: swinging left and right down the path, or, at the text sizes whose words
    /// need the whole width, all along its leading edge.
    private func across(_ index: Int) -> CGFloat {
        guard !traitCollection.preferredContentSizeCategory.isAccessibilityCategory else { return PathMapNodeView.diameter / 2 }
        let swing = min(bounds.width / 2 - PathMapNodeView.diameter / 2, 150)
        return bounds.midX + swing * CGFloat(sin(Double(index) * 0.95))
    }

    private func trail(through points: [CGPoint]) -> UIBezierPath {
        let path = UIBezierPath()
        guard let first = points.first else { return path }
        path.move(to: first)
        for (previous, next) in zip(points, points.dropFirst()) {
            let midY = (previous.y + next.y) / 2
            path.addCurve(to: next, controlPoint1: CGPoint(x: previous.x, y: midY), controlPoint2: CGPoint(x: next.x, y: midY))
        }
        return path
    }

    func focusFrame() -> CGRect? {
        if let current = nodes.first(where: { $0.state == .current }) {
            return nodeViews[current.index].frame
        }
        return crownView?.frame
    }

    func shake(lessonAt index: Int) {
        guard nodeViews.indices.contains(index), !UIAccessibility.isReduceMotionEnabled else { return }
        let animation = CAKeyframeAnimation(keyPath: "transform.translation.x")
        animation.preferredFrameRateRange = MidgarFrameRate.motion.range()
        animation.values = [0, -8, 8, -5, 5, 0]
        animation.duration = 0.4
        nodeViews[index].layer.add(animation, forKey: "shake")
    }
}

/// One stop on the path: a round node with the lesson's glyph or the crown, and beside it which lesson it is and its
/// title.
final class PathMapNodeView: UIControl {
    static let diameter: CGFloat = 72
    static let gap: CGFloat = 16

    private let circle = UIView()
    private let icon = UIImageView()
    private let eyebrow = UILabel()
    private let titleLabel = UILabel()

    /// Where the round node's middle is in the view, which the trail runs through.
    private(set) var nodeCenter = CGPoint.zero

    convenience init(lesson node: PathMapViewModel.Node, accent: UIColor) {
        self.init(frame: .zero)
        let symbol: String
        switch node.state {
        case .completed: symbol = "checkmark"
        case .current: symbol = "book.fill"
        case .ahead: symbol = "lock.fill"
        }
        let lesson = String(localized: "Lesson \(node.index + 1)")
        let call = node.index == 0 ? String(localized: "Start") : String(localized: "Next")
        style(state: node.state, accent: accent, symbol: symbol, over: node.state == .current ? "\(lesson) · \(call)" : lesson)
        titleLabel.text = node.title
        accessibilityLabel = "\(lesson): \(node.title)"
        switch node.state {
        case .completed: accessibilityValue = String(localized: "Completed")
        case .current: accessibilityValue = String(localized: "Up next")
        case .ahead: accessibilityValue = String(localized: "Locked until the lessons before it are done")
        }
    }

    convenience init(crown: PathMapViewModel.CrownState, accent: UIColor) {
        self.init(frame: .zero)
        let gold = PapyrusDesignSystem.Colors.Core.goldLeaf
        switch crown {
        case .mastered(let score):
            style(state: .completed, accent: gold, symbol: "crown.fill", over: String(localized: "Mastery Test"))
            titleLabel.text = score.map { String(localized: "Mastered · \($0)%") } ?? String(localized: "Mastered")
        case .ready:
            style(state: .current, accent: gold, symbol: "crown.fill", over: String(localized: "Ready"))
            titleLabel.text = String(localized: "Mastery Test")
        case .sealed:
            style(state: .ahead, accent: gold, symbol: "crown", over: nil)
            titleLabel.text = String(localized: "Mastery Test")
        }
        accessibilityLabel = String(localized: "Mastery Test")
        accessibilityValue = titleLabel.text
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        circle.isUserInteractionEnabled = false
        circle.layer.cornerRadius = Self.diameter / 2
        icon.contentMode = .center
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 26, weight: .semibold)
        titleLabel.font = PapyrusDesignSystem.Typography.serif(16, weight: .semibold, textStyle: .callout)
        for label in [eyebrow, titleLabel] {
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 0
        }
        [circle, eyebrow, titleLabel].forEach(addSubview)
        circle.addSubview(icon)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The node is opaque in every state, so the trail runs up to it and never through it.
    private func style(state: PathMapViewModel.NodeState, accent: UIColor, symbol: String, over text: String?) {
        icon.image = UIImage(systemName: symbol)
        let ink: UIColor
        switch state {
        case .completed:
            circle.backgroundColor = accent
            icon.tintColor = PapyrusDesignSystem.Colors.Core.ink
            titleLabel.textColor = PapyrusDesignSystem.Colors.Dynamic.secondaryText
            ink = accent
        case .current:
            circle.backgroundColor = accent.mixed(with: PapyrusDesignSystem.Colors.Core.night, 0.76)
            circle.layer.borderWidth = 3
            circle.layer.borderColor = accent.cgColor
            icon.tintColor = accent
            circle.layer.shadowColor = accent.cgColor
            circle.layer.shadowOpacity = 0.7
            circle.layer.shadowRadius = 18
            circle.layer.shadowOffset = .zero
            titleLabel.textColor = PapyrusDesignSystem.Colors.Dynamic.primaryText
            ink = accent
            pulse()
        case .ahead:
            circle.backgroundColor = PapyrusDesignSystem.Colors.Core.surfaceRaised
            circle.layer.borderWidth = 1
            circle.layer.borderColor = UIColor.white.withAlphaComponent(0.1).cgColor
            icon.tintColor = PapyrusDesignSystem.Colors.Dynamic.tertiaryText
            titleLabel.textColor = PapyrusDesignSystem.Colors.Dynamic.tertiaryText
            ink = PapyrusDesignSystem.Colors.Dynamic.tertiaryText
        }
        eyebrow.attributedText = text.map {
            NSAttributedString(string: $0.uppercased(with: .current), attributes: [
                .kern: 1.2, .foregroundColor: ink, .font: PapyrusDesignSystem.Typography.sans(11, weight: .bold, textStyle: .caption2),
            ])
        }
    }

    private func pulse() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let animation = CABasicAnimation(keyPath: "transform.scale")
        animation.preferredFrameRateRange = MidgarFrameRate.ambient.range()
        animation.fromValue = 1
        animation.toValue = 1.07
        animation.duration = 1.1
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        circle.layer.add(animation, forKey: "pulse")
    }

    /// Sizes the view around the node and its words, set `width` points wide after the node or before it, and centred on
    /// its height.
    func fit(textAfterNode isAfter: Bool, width: CGFloat) {
        let room = CGSize(width: width, height: .greatestFiniteMagnitude)
        let over = eyebrow.attributedText == nil ? .zero : eyebrow.sizeThatFits(room)
        let title = titleLabel.sizeThatFits(room)
        let gap: CGFloat = over.height > 0 ? 3 : 0
        let words = over.height + gap + title.height
        let height = max(Self.diameter, words)
        bounds.size = CGSize(width: Self.diameter + Self.gap + width, height: height)
        let textX = isAfter ? Self.diameter + Self.gap : 0
        circle.bounds.size = CGSize(width: Self.diameter, height: Self.diameter)
        circle.center = CGPoint(x: isAfter ? Self.diameter / 2 : bounds.width - Self.diameter / 2, y: height / 2)
        circle.layer.shadowPath = UIBezierPath(ovalIn: circle.bounds).cgPath
        icon.frame = circle.bounds
        eyebrow.frame = CGRect(x: textX, y: (height - words) / 2, width: width, height: over.height)
        titleLabel.frame = CGRect(x: textX, y: eyebrow.frame.maxY + gap, width: width, height: title.height)
        for label in [eyebrow, titleLabel] { label.textAlignment = isAfter ? .left : .right }
        nodeCenter = circle.center
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.12) {
                self.circle.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.92, y: 0.92) : .identity
            }
        }
    }
}

extension PathMapViewController: DuoSideBarHost {
    func refreshDuoSideBar() { installSideBar() }
}
