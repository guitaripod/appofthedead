import UIKit
import AVFoundation
import MidgarCore

final class BookReaderViewController: UIViewController {
    
    
    
    let viewModel: BookReaderViewModel
    var speechSynthesizer: AVSpeechSynthesizer?
    var speechTextBase = 0
    var spokenCharacterOffset = 0
    var speechRestartWorkItem: DispatchWorkItem?
    private var readingTimer: Timer?
    private var panGestureStartPosition: CGFloat = 0
    var autoScrollTimer: Timer?
    var controlsHidden = false
    var isNavigatingChapter = false
    var hasRestoredPosition = false
    var textSelectionHandler: BookReaderTextSelectionHandler?
    var activeOracleExplanation: OracleTextExplanationView?
    var currentHighlights: [BookHighlight] = []
    var highlightViews: [UIView] = []
    var chapterStartPositions: [Int] = []
    /// What the labels under the book say now, so a scroll sets their words only when one of them changes.
    private var toldProgress: [Int] = []
    
    
    
    lazy var headerView: UIView = {
        let view = UIView()
        view.backgroundColor = PapyrusDesignSystem.Colors.beige
        return view
    }()
    
    lazy var backButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "xmark"), for: .normal)
        button.tintColor = PapyrusDesignSystem.Colors.ancientInk
        button.addTarget(self, action: #selector(dismissTapped), for: .touchUpInside)
        return button
    }()
    
    lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.font = PapyrusDesignSystem.Typography.serif(16, weight: .semibold, textStyle: .headline)
        label.textColor = PapyrusDesignSystem.Colors.ancientInk
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.8
        return label
    }()
    
    lazy var settingsButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "textformat.size"), for: .normal)
        button.tintColor = PapyrusDesignSystem.Colors.ancientInk
        button.addTarget(self, action: #selector(settingsTapped), for: .touchUpInside)
        return button
    }()
    
    lazy var chapterLabel: UILabel = {
        let label = UILabel()
        label.text = viewModel.book.title
        label.font = PapyrusDesignSystem.Typography.caption1()
        label.textColor = PapyrusDesignSystem.Colors.secondaryText
        label.textAlignment = .center
        label.isAccessibilityElement = false
        return label
    }()

    /// How far the header reaches below the status bar, and where the text starts and ends under the bars.
    static let headerHeight: CGFloat = 68
    static let textTop: CGFloat = headerHeight + 20
    static let textBottom: CGFloat = 100
    
    lazy var textView: BookReaderTextView = {
        let textView = BookReaderTextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.backgroundColor = .clear
        textView.textContainerInset = UIEdgeInsets(top: Self.textTop, left: 20, bottom: Self.textBottom, right: 20)
        textView.showsVerticalScrollIndicator = false
        textView.delegate = self
        return textView
    }()
    
    lazy var papyrusBackgroundView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.alpha = 0.3
        return imageView
    }()
    
    lazy var progressView: UIProgressView = {
        let progress = UIProgressView(progressViewStyle: .default)
        progress.progressTintColor = PapyrusDesignSystem.Colors.goldLeaf
        progress.trackTintColor = PapyrusDesignSystem.Colors.secondaryText.withAlphaComponent(0.2)
        return progress
    }()
    
    lazy var bottomToolbar: UIView = {
        let view = UIView()
        view.backgroundColor = PapyrusDesignSystem.Colors.beige
        return view
    }()
    
    lazy var previousChapterButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        button.tintColor = PapyrusDesignSystem.Colors.ancientInk
        button.addTarget(self, action: #selector(previousChapterTapped), for: .touchUpInside)
        return button
    }()
    
    lazy var playPauseButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "play.fill"), for: .normal)
        button.tintColor = PapyrusDesignSystem.Colors.goldLeaf
        button.addTarget(self, action: #selector(playPauseTapped), for: .touchUpInside)
        button.transform = CGAffineTransform(scaleX: 1.3, y: 1.3)
        return button
    }()
    
    lazy var nextChapterButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "chevron.right"), for: .normal)
        button.tintColor = PapyrusDesignSystem.Colors.ancientInk
        button.addTarget(self, action: #selector(nextChapterTapped), for: .touchUpInside)
        return button
    }()
    
    lazy var bookmarkButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "bookmark"), for: .normal)
        button.tintColor = PapyrusDesignSystem.Colors.ancientInk
        button.addTarget(self, action: #selector(bookmarkTapped), for: .touchUpInside)
        return button
    }()

    lazy var speechButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "speaker.wave.2"), for: .normal)
        button.tintColor = PapyrusDesignSystem.Colors.ancientInk
        button.accessibilityLabel = String(localized: "Listen to chapter")
        button.addTarget(self, action: #selector(speechTapped), for: .touchUpInside)
        return button
    }()
    
    lazy var percentageLabel: UILabel = {
        let label = UILabel()
        label.font = PapyrusDesignSystem.Typography.caption1()
        label.textColor = PapyrusDesignSystem.Colors.secondaryText
        label.textAlignment = .right
        return label
    }()
    
    lazy var readingTimeLabel: UILabel = {
        let label = UILabel()
        label.font = PapyrusDesignSystem.Typography.caption1()
        label.textColor = PapyrusDesignSystem.Colors.secondaryText
        label.textAlignment = .left
        return label
    }()
    
    
    
    
    init(viewModel: BookReaderViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    let foldAvoiding = FoldAvoidingLayout()

    override func viewDidLoad() {
        super.viewDidLoad()
        foldAvoiding.install(in: view)
        setupUI()
        setupTextSelection()
        bindViewModel()
        startReadingTimer()
        
        // iPad-specific layout enhancements
        updateLayoutForIPad()
        
        
        viewModel.loadCurrentChapter()
        
        
        loadHighlights()
        installSideBar()
        
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appWillResignActive),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        MidgarSignals.noteScreen("book_reader")
        installSideBar()
    }

    /// The foot of the vertical bar holds what the page's own footer holds: the type, the bookmark, the voice and the
    /// next chapter, all inside the right thumb.
    private func installSideBar() {
        let items = [
            DuoSideBar.item(String(localized: "Type"), symbol: "textformat.size", target: self, action: #selector(settingsTapped)),
            DuoSideBar.item(String(localized: "Bookmark"), symbol: "bookmark.fill", target: self, action: #selector(bookmarkTapped)),
            DuoSideBar.item(String(localized: "Read"), symbol: "speaker.wave.2.fill", target: self, action: #selector(speechTapped)),
            DuoSideBar.item(String(localized: "Next"), symbol: "chevron.right", target: self, action: #selector(nextChapterTapped), keeping: true)
        ]
        DuoSideBar.install(items, on: self)
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopSpeech()
        stopAutoScroll()
        stopReadingTimer()
        viewModel.saveAll()
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    
    
    func setupUI() {
        view.backgroundColor = UIColor(hex: viewModel.preferences.backgroundColor) ?? PapyrusDesignSystem.Colors.background
        
        
        view.addSubview(papyrusBackgroundView)
        view.addSubview(textView)
        view.addSubview(headerView)
        view.addSubview(bottomToolbar)
        
        
        createPapyrusTexture()
        
        headerView.addSubview(backButton)
        headerView.addSubview(titleLabel)
        headerView.addSubview(settingsButton)
        headerView.addSubview(chapterLabel)
        headerView.addSubview(progressView)
        
        bottomToolbar.addSubview(previousChapterButton)
        bottomToolbar.addSubview(playPauseButton)
        bottomToolbar.addSubview(nextChapterButton)
        bottomToolbar.addSubview(bookmarkButton)
        bottomToolbar.addSubview(speechButton)
        bottomToolbar.addSubview(readingTimeLabel)
        bottomToolbar.addSubview(percentageLabel)
        
        
        headerView.translatesAutoresizingMaskIntoConstraints = false
        backButton.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        chapterLabel.translatesAutoresizingMaskIntoConstraints = false
        progressView.translatesAutoresizingMaskIntoConstraints = false
        textView.translatesAutoresizingMaskIntoConstraints = false
        bottomToolbar.translatesAutoresizingMaskIntoConstraints = false
        previousChapterButton.translatesAutoresizingMaskIntoConstraints = false
        playPauseButton.translatesAutoresizingMaskIntoConstraints = false
        nextChapterButton.translatesAutoresizingMaskIntoConstraints = false
        bookmarkButton.translatesAutoresizingMaskIntoConstraints = false
        speechButton.translatesAutoresizingMaskIntoConstraints = false
        readingTimeLabel.translatesAutoresizingMaskIntoConstraints = false
        percentageLabel.translatesAutoresizingMaskIntoConstraints = false
        
        papyrusBackgroundView.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            
            papyrusBackgroundView.topAnchor.constraint(equalTo: view.topAnchor),
            papyrusBackgroundView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            papyrusBackgroundView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            papyrusBackgroundView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            
            
            headerView.topAnchor.constraint(equalTo: view.topAnchor),
            headerView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            headerView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: Self.headerHeight),
            
            backButton.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 16),
            backButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            backButton.widthAnchor.constraint(equalToConstant: 44),
            backButton.heightAnchor.constraint(equalToConstant: 44),
            
            titleLabel.topAnchor.constraint(equalTo: backButton.centerYAnchor, constant: -3),
            titleLabel.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 8),
            titleLabel.trailingAnchor.constraint(equalTo: settingsButton.leadingAnchor, constant: -8),
            
            settingsButton.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -16),
            settingsButton.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),
            settingsButton.widthAnchor.constraint(equalToConstant: 44),
            settingsButton.heightAnchor.constraint(equalToConstant: 44),
            
            chapterLabel.bottomAnchor.constraint(equalTo: titleLabel.topAnchor, constant: -1),
            chapterLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            chapterLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            
            progressView.bottomAnchor.constraint(equalTo: headerView.bottomAnchor),
            progressView.leadingAnchor.constraint(equalTo: headerView.leadingAnchor),
            progressView.trailingAnchor.constraint(equalTo: headerView.trailingAnchor),
            progressView.heightAnchor.constraint(equalToConstant: 2),
            
            
            textView.topAnchor.constraint(equalTo: view.topAnchor),
            textView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            textView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            
            
            bottomToolbar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            bottomToolbar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            bottomToolbar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -80),
            bottomToolbar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            
            
            playPauseButton.centerXAnchor.constraint(equalTo: foldAvoiding.guide.centerXAnchor),
            playPauseButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -40),
            
            previousChapterButton.trailingAnchor.constraint(equalTo: playPauseButton.leadingAnchor, constant: -40),
            previousChapterButton.centerYAnchor.constraint(equalTo: playPauseButton.centerYAnchor),
            
            nextChapterButton.leadingAnchor.constraint(equalTo: playPauseButton.trailingAnchor, constant: 40),
            nextChapterButton.centerYAnchor.constraint(equalTo: playPauseButton.centerYAnchor),
            
            bookmarkButton.trailingAnchor.constraint(equalTo: bottomToolbar.trailingAnchor, constant: -20),
            bookmarkButton.centerYAnchor.constraint(equalTo: playPauseButton.centerYAnchor),

            speechButton.leadingAnchor.constraint(equalTo: bottomToolbar.leadingAnchor, constant: 20),
            speechButton.centerYAnchor.constraint(equalTo: playPauseButton.centerYAnchor),

            readingTimeLabel.leadingAnchor.constraint(equalTo: bottomToolbar.leadingAnchor, constant: 20),
            readingTimeLabel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
            
            percentageLabel.trailingAnchor.constraint(equalTo: bottomToolbar.trailingAnchor, constant: -20),
            percentageLabel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8)
        ])
        
        setupGestures()
        applyReadingPreferences()
    }
    
    
    private func setupGestures() {
        
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tapGesture.delegate = self
        textView.addGestureRecognizer(tapGesture)
        
        
        let panGesture = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        panGesture.isEnabled = false 
        view.addGestureRecognizer(panGesture)
    }
    
    private func bindViewModel() {
        viewModel.onContentUpdate = { [weak self] in
            self?.updateContent()
            self?.updateChapterInfo()
            
            
            
            DispatchQueue.main.async { [weak self] in
                self?.scrollToCurrentChapter(animated: false, useStoredPosition: true)
                
                self?.hasRestoredPosition = true
                
                self?.updateProgress()
            }
        }
        
        viewModel.onProgressUpdate = { [weak self] in
            self?.updateProgress()
        }
        
        viewModel.onPreferencesUpdate = { [weak self] in
            self?.applyReadingPreferences()
        }
    }
    
    
    
    @objc func dismissTapped() {
        viewModel.saveAll() 
        dismiss(animated: true)
    }
    
    @objc private func appWillResignActive() {
        viewModel.saveAll() 
    }
    
    @objc private func settingsTapped() {
        let settingsVC = BookReaderSettingsViewController(preferences: viewModel.preferences)
        settingsVC.delegate = self
        
        if #available(iOS 15.0, *) {
            if let sheet = settingsVC.sheetPresentationController {
                sheet.detents = [.medium(), .large()]
                sheet.selectedDetentIdentifier = .medium
                sheet.prefersGrabberVisible = true
                sheet.prefersScrollingExpandsWhenScrolledToEdge = true
            }
        }
        
        present(settingsVC, animated: true)
    }
    
    @objc func previousChapterTapped() {
        stopSpeech()
        stopAutoScroll()
        
        isNavigatingChapter = true
        viewModel.goToPreviousChapter()
        
        
        updateChapterInfo()
        
        
        DispatchQueue.main.async { [weak self] in
            self?.scrollToCurrentChapter(animated: true)
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self?.isNavigatingChapter = false
            }
        }
    }
    
    @objc func nextChapterTapped() {
        stopSpeech()
        stopAutoScroll()
        
        isNavigatingChapter = true
        viewModel.goToNextChapter()
        
        
        updateChapterInfo()
        
        
        DispatchQueue.main.async { [weak self] in
            self?.scrollToCurrentChapter(animated: true)
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self?.isNavigatingChapter = false
            }
        }
    }
    
    func updateChapterInfo() {
        titleLabel.text = viewModel.currentChapterTitle
        titleLabel.accessibilityLabel = String(localized: "Chapter \(viewModel.currentChapterIndex + 1) of \(viewModel.book.chapters.count): \(viewModel.currentChapterTitle)")
        updateNavigationButtons()
        updateProgress()
    }
    
    @objc private func playPauseTapped() {
        if autoScrollTimer != nil {
            stopAutoScroll()
        } else {
            startAutoScroll()
        }
    }

    @objc private func speechTapped() {
        guard let synthesizer = speechSynthesizer, synthesizer.isSpeaking else {
            startSpeech()
            return
        }

        if synthesizer.isPaused {
            continueSpeech()
        } else {
            pauseSpeech()
        }
    }
    
    @objc private func bookmarkTapped() {
        viewModel.toggleBookmark()
        updateBookmarkButton()
        
        
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }
    
    
    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        toggleUIVisibility()
    }
    
    
    
    func startAutoScroll() {
        let speed = Double(viewModel.preferences.autoScrollSpeed ?? 50.0)
        let interval = 1.0 / speed
        
        autoScrollTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            
            let currentOffset = self.textView.contentOffset.y
            let newOffset = currentOffset + 1
            
            if newOffset < self.textView.contentSize.height - self.textView.bounds.height {
                self.textView.setContentOffset(CGPoint(x: 0, y: newOffset), animated: false)
            } else {
                self.stopAutoScroll()
                if self.viewModel.canGoNext {
                    self.viewModel.goToNextChapter()
                    self.startAutoScroll()
                }
            }
        }
        
        playPauseButton.setImage(UIImage(systemName: "pause.fill"), for: .normal)
    }
    
    func stopAutoScroll() {
        autoScrollTimer?.invalidate()
        autoScrollTimer = nil
        playPauseButton.setImage(UIImage(systemName: "play.fill"), for: .normal)
    }
    
    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        
    }
    
    
    
    
    private func scrollToCurrentChapter(animated: Bool, useStoredPosition: Bool = false) {
        guard viewModel.currentChapterIndex < chapterStartPositions.count else { return }
        guard viewModel.currentChapterIndex < viewModel.book.chapters.count else { return }
        
        
        if textView.contentSize.height <= 0 || chapterStartPositions.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.scrollToCurrentChapter(animated: animated, useStoredPosition: useStoredPosition)
            }
            return
        }
        
        let layoutManager = textView.layoutManager
        let textContainer = textView.textContainer
        
        
        let chapterStartPosition = chapterStartPositions[viewModel.currentChapterIndex]
        
        
        guard chapterStartPosition < textView.text.count else { return }
        
        
        layoutManager.ensureLayout(for: textContainer)
        
        
        let chapterEndPosition: Int
        if viewModel.currentChapterIndex < chapterStartPositions.count - 1 {
            chapterEndPosition = chapterStartPositions[viewModel.currentChapterIndex + 1]
        } else {
            chapterEndPosition = textView.text.count
        }
        let chapterLength = chapterEndPosition - chapterStartPosition
        
        
        let targetCharPosition: Int
        if useStoredPosition && viewModel.preferences.scrollPosition > 0 {
            
            targetCharPosition = chapterStartPosition + Int(Double(chapterLength) * viewModel.preferences.scrollPosition)
        } else {
            
            targetCharPosition = chapterStartPosition
        }
        
        
        let glyphRange = layoutManager.glyphRange(forCharacterRange: NSRange(location: targetCharPosition, length: 1), actualCharacterRange: nil)
        let rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
        
        
        let yOffset = rect.origin.y - textView.textContainerInset.top
        let offsets = scrollableOffsets
        let targetOffset = CGPoint(x: 0, y: min(max(offsets.lowerBound, yOffset), offsets.upperBound))
        
        if animated {
            UIView.animate(withDuration: 0.3, animations: {
                self.textView.setContentOffset(targetOffset, animated: false)
            }) { _ in
                
                if !useStoredPosition {
                    self.viewModel.updateScrollPosition(0)
                }
            }
        } else {
            textView.setContentOffset(targetOffset, animated: false)
            
            if !useStoredPosition {
                viewModel.updateScrollPosition(0)
            }
        }
    }
    
    private func restoreReadingPosition() {
        
        guard !hasRestoredPosition else { return }
        
        
        guard textView.contentSize.height > 0 else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.restoreReadingPosition()
            }
            return
        }
        
        hasRestoredPosition = true
        
        
        let offsets = scrollableOffsets
        let targetY = offsets.lowerBound + viewModel.readingProgress * (offsets.upperBound - offsets.lowerBound)
        textView.setContentOffset(CGPoint(x: 0, y: targetY), animated: false)
    }

    /// The offsets the text scrolls between: from its resting offset, which the safe area puts above zero so the
    /// first heading clears the header, to its last line.
    private var scrollableOffsets: ClosedRange<CGFloat> {
        let top = -textView.adjustedContentInset.top
        let bottom = textView.contentSize.height + textView.adjustedContentInset.bottom - textView.bounds.height
        return top...max(top, bottom)
    }
    
    private func updateProgress() {
        progressView.progress = Float(viewModel.readingProgress)
        let timeRemaining = calculateTimeRemaining()
        let told = [Int(viewModel.readingProgress * 100), Int(timeRemaining) / 60, Int(viewModel.totalReadingTime) / 60, timeRemaining > 0 ? 1 : 0]
        guard told != toldProgress else { return }
        toldProgress = told
        percentageLabel.text = "\(told[0])%"
        
        
        if timeRemaining > 0 {
            readingTimeLabel.text = String(localized: "~\(formatReadingTime(timeRemaining)) left")
        } else {
            
            if viewModel.readingProgress > 0.95 {
                readingTimeLabel.text = String(localized: "Almost done!")
            } else if viewModel.totalReadingTime < 60 {
                
                readingTimeLabel.text = String(localized: "Reading \(formatReadingTime(viewModel.totalReadingTime))")
            } else {
                readingTimeLabel.text = String(localized: "Calculating...")
            }
        }
    }
    
    private func updateNavigationButtons() {
        previousChapterButton.isEnabled = viewModel.canGoPrevious
        nextChapterButton.isEnabled = viewModel.canGoNext
        previousChapterButton.alpha = viewModel.canGoPrevious ? 1.0 : 0.3
        nextChapterButton.alpha = viewModel.canGoNext ? 1.0 : 0.3
    }
    
    private func updateBookmarkButton() {
        let imageName = viewModel.hasBookmarkAtCurrentPosition ? "bookmark.fill" : "bookmark"
        bookmarkButton.setImage(UIImage(systemName: imageName), for: .normal)
    }
    
    
    private func toggleUIVisibility() {
        controlsHidden = !controlsHidden
        
        UIView.animate(withDuration: 0.3) {
            if self.controlsHidden {
                self.headerView.transform = CGAffineTransform(translationX: 0, y: -self.headerView.bounds.height)
                self.bottomToolbar.transform = CGAffineTransform(translationX: 0, y: self.bottomToolbar.bounds.height)
            } else {
                self.headerView.transform = .identity
                self.bottomToolbar.transform = .identity
            }
        }
    }
    
    
    
    
    
    private func startReadingTimer() {
        readingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.viewModel.incrementReadingTime()
        }
    }
    
    private func stopReadingTimer() {
        readingTimer?.invalidate()
        readingTimer = nil
    }
    
    
    
    func startSpeech(fromOffset offset: Int = 0) {
        if speechSynthesizer == nil {
            speechSynthesizer = AVSpeechSynthesizer()
            speechSynthesizer?.delegate = self
        }

        let content = viewModel.currentContent as NSString
        let clampedOffset = min(max(0, offset), content.length)
        speechTextBase = clampedOffset
        spokenCharacterOffset = clampedOffset

        let utterance = AVSpeechUtterance(string: content.substring(from: clampedOffset))
        utterance.rate = speechRate()
        utterance.voice = resolveSpeechVoice()

        speechSynthesizer?.speak(utterance)
        speechButton.setImage(UIImage(systemName: "speaker.wave.2.fill"), for: .normal)
    }

    private func pauseSpeech() {
        speechSynthesizer?.pauseSpeaking(at: .immediate)
        speechButton.setImage(UIImage(systemName: "speaker.wave.2"), for: .normal)
    }

    private func continueSpeech() {
        speechSynthesizer?.continueSpeaking()
        speechButton.setImage(UIImage(systemName: "speaker.wave.2.fill"), for: .normal)
    }

    func stopSpeech() {
        speechSynthesizer?.stopSpeaking(at: .immediate)
        speechButton.setImage(UIImage(systemName: "speaker.wave.2"), for: .normal)
    }

    /// Maps the user-facing 0.5x-2.0x TTS speed multiplier onto AVSpeechUtterance's
    /// 0.0-1.0 rate scale, where the default rate represents 1.0x.
    private func speechRate() -> Float {
        let rate = AVSpeechUtteranceDefaultSpeechRate * Float(viewModel.preferences.ttsSpeed)
        return min(AVSpeechUtteranceMaximumSpeechRate, max(AVSpeechUtteranceMinimumSpeechRate, rate))
    }

    /// Resolves the voice name the settings sheet stored to an installed voice of the book's language, falling back to
    /// that language's system voice.
    private func resolveSpeechVoice() -> AVSpeechSynthesisVoice? {
        BookSpeechVoices.voice(named: viewModel.preferences.ttsVoice)
    }
    
    
    
    private func formatReadingTime(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds) / 60
        let hours = minutes / 60
        let remainingMinutes = minutes % 60
        
        if hours > 0 {
            return String(localized: "\(hours)h \(remainingMinutes)m")
        } else {
            return String(localized: "\(minutes)m")
        }
    }
    
    private func calculateTimeRemaining() -> TimeInterval {
        
        guard viewModel.totalReadingTime > 60 else { return 0 }
        guard viewModel.readingProgress > 0.01 else { return 0 }
        
        
        let timePerProgress = viewModel.totalReadingTime / viewModel.readingProgress
        
        
        let remainingProgress = 1.0 - viewModel.readingProgress
        
        
        let estimatedTimeRemaining = remainingProgress * timePerProgress
        
        
        return min(estimatedTimeRemaining, 36000)
    }
    
    private func createPapyrusTexture() {
        
        let size = CGSize(width: 100, height: 100)
        UIGraphicsBeginImageContextWithOptions(size, false, 0)
        
        guard let context = UIGraphicsGetCurrentContext() else { return }
        
        
        context.setFillColor(UIColor(hex: "#F5E6D3")?.cgColor ?? UIColor.systemBackground.cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        
        
        context.setStrokeColor(UIColor(hex: "#E5D6C3")?.withAlphaComponent(0.3).cgColor ?? UIColor.gray.cgColor)
        context.setLineWidth(0.5)
        
        for i in stride(from: 0, to: 100, by: 5) {
            let startX = CGFloat.random(in: 0...5)
            let endX = CGFloat.random(in: 95...100)
            context.move(to: CGPoint(x: startX, y: CGFloat(i)))
            context.addLine(to: CGPoint(x: endX, y: CGFloat(i) + CGFloat.random(in: -2...2)))
            context.strokePath()
        }
        
        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        papyrusBackgroundView.image = image
    }
    
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
            applyReadingPreferences()
        }
        
        // Update layout for iPad when size classes change
        if traitCollection.horizontalSizeClass != previousTraitCollection?.horizontalSizeClass ||
           traitCollection.verticalSizeClass != previousTraitCollection?.verticalSizeClass {
            updateLayoutForIPad()
        }
    }
}


extension UIColor {
    func toHexString() -> String {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        
        getRed(&r, green: &g, blue: &b, alpha: &a)
        
        let rgb: Int = (Int)(r*255)<<16 | (Int)(g*255)<<8 | (Int)(b*255)<<0
        
        return String(format: "#%06x", rgb)
    }
}

extension BookReaderViewController: DuoSideBarHost {
    func refreshDuoSideBar() { installSideBar() }
}
