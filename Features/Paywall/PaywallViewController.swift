import AppOfTheDeadCore
import MidgarCommerce
import MidgarOffersUI
import MidgarStage
import SafariServices
import UIKit

class PaywallViewController: UIViewController {

    private let viewModel: PaywallViewModel

    private let dismissButton = UIButton()
    private let scrollView = UIScrollView()
    private let contentStackView = UIStackView()
    let heroView = MidgarHeroView(look: PaywallStage.look)
    var heroHeight: NSLayoutConstraint?
    var heroRoom: PaywallHeroRoom?
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let featuresStackView = UIStackView()
    private let plansStackView = UIStackView()
    private let timelineContainer = UIStackView()
    private let noPaymentLabel = UILabel()
    private let aLaCarteButton = UIButton(type: .system)
    private let oracleWisdomButton = UIButton(type: .system)
    private let bottomBar = UIVisualEffectView(effect: PapyrusDesignSystem.Glass.effect())
    private let ctaButton = UIButton(type: .system)
    private let disclosureLabel = UILabel()
    private let legalStackView = UIStackView()
    private let documentLinks = UIStackView()
    private lazy var restoreLink = makeFooterLink(title: Self.restoreTitle) { [weak self] in
        self?.handleRestorePurchases()
    }

    private static var restoreTitle: String { String(localized: "Restore Purchases") }

    private var planCardViews: [PlanCardView] = []
    private var pathPreviewAnimator: PathPreviewAnimator?
    private var pathPreviews: [String: PathPreview] = [:]
    private var beliefSystems: [BeliefSystem] = []
    private var purchaseLoadingView: UIActivityIndicatorView?

    private let selectionFeedback = UISelectionFeedbackGenerator()
    private let notificationFeedback = UINotificationFeedbackGenerator()
    private var hasNotedShown = false

    init(reason: PaywallReason = .generalUpgrade, journey: PaywallJourney = .live()) {
        self.viewModel = PaywallViewModel(reason: reason, journey: journey)
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private let foldAvoiding = FoldAvoidingLayout()
    private let foldBenefitsColumn = UIStackView()
    private var isBenefitsColumnShown = false

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        foldAvoiding.update(in: view)
        placeBenefitsColumn()
        fitHero()
        foldLegalLinks()
    }

    /// A book pose puts the fold through the paywall. The benefits then move into the panel the fold leaves empty,
    /// beside the plans, instead of letting a 455 pt column of night sit beside the offer.
    private func placeBenefitsColumn() {
        let panelWidth = foldAvoiding.guide.layoutFrame.minX - view.safeAreaLayoutGuide.layoutFrame.minX
        let wanted = panelWidth > 320
        guard wanted != isBenefitsColumnShown else { return }
        isBenefitsColumnShown = wanted
        if wanted {
            mountBenefitsColumn(panelWidth: panelWidth)
        } else {
            foldBenefitsColumn.removeArrangedSubview(featuresStackView)
            featuresStackView.removeFromSuperview()
            contentStackView.insertArrangedSubview(featuresStackView, at: min(1, contentStackView.arrangedSubviews.count))
            foldBenefitsColumn.isHidden = true
        }
    }

    private func mountBenefitsColumn(panelWidth: CGFloat) {
        if foldBenefitsColumn.superview == nil {
            foldBenefitsColumn.axis = .vertical
            foldBenefitsColumn.spacing = PapyrusDesignSystem.Spacing.large
            foldBenefitsColumn.translatesAutoresizingMaskIntoConstraints = false
            view.insertSubview(foldBenefitsColumn, belowSubview: dismissButton)
            NSLayoutConstraint.activate([
                foldBenefitsColumn.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 32),
                foldBenefitsColumn.trailingAnchor.constraint(equalTo: foldAvoiding.guide.leadingAnchor, constant: -32),
                foldBenefitsColumn.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            ])
        }
        featuresStackView.removeFromSuperview()
        foldBenefitsColumn.addArrangedSubview(foldBenefitsColumnHeading())
        foldBenefitsColumn.addArrangedSubview(featuresStackView)
        foldBenefitsColumn.isHidden = false
    }

    private func foldBenefitsColumnHeading() -> UILabel {
        let label = UILabel()
        label.text = String(localized: "What you open")
        label.font = PapyrusDesignSystem.Typography.title2()
        label.textColor = PapyrusDesignSystem.Colors.Dynamic.primaryText
        label.numberOfLines = 0
        return label
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        foldAvoiding.install(in: view)
        setupUI()
        bindViewModel()
        loadPathPreviews()
        loadBeliefSystems()
        viewModel.loadProducts()
        selectionFeedback.prepare()

        pathPreviewAnimator = PathPreviewAnimator(containerView: view)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        noteShownOnce()
        noteCampaignShown()
    }

    /// Reports a campaign's price once it is on screen.
    private func noteCampaignShown() {
        guard viewIfLoaded?.window != nil else { return }
        viewModel.runningCampaign?.didShow()
    }

    /// Reports the paywall once per presentation, not again when a sheet over it closes.
    private func noteShownOnce() {
        guard !hasNotedShown else { return }
        hasNotedShown = true
        MidgarPaywallMoments.noteShown(placement: viewModel.reason.placement)
    }

    private func setupUI() {
        view.backgroundColor = PapyrusDesignSystem.Colors.background
        let backdrop = UnderworldBackdropView(seed: 41)
        backdrop.glowCenter = CGPoint(x: 0.5, y: -0.1)
        backdrop.glowIntensity = 0.3
        backdrop.frame = view.bounds
        backdrop.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(backdrop)

        setupDismissButton()
        setupBottomBar()
        setupScrollContent()
    }

    private func setupDismissButton() {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .bold))
        config.baseForegroundColor = PapyrusDesignSystem.Colors.Dynamic.secondaryText
        dismissButton.configuration = config

        let glassCircle = PapyrusDesignSystem.Glass.makeCard(cornerRadius: 18, interactive: true)
        glassCircle.isUserInteractionEnabled = false
        glassCircle.translatesAutoresizingMaskIntoConstraints = false
        dismissButton.insertSubview(glassCircle, at: 0)

        dismissButton.addAction(UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        }, for: .touchUpInside)
        dismissButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(dismissButton)

        NSLayoutConstraint.activate([
            glassCircle.topAnchor.constraint(equalTo: dismissButton.topAnchor),
            glassCircle.leadingAnchor.constraint(equalTo: dismissButton.leadingAnchor),
            glassCircle.trailingAnchor.constraint(equalTo: dismissButton.trailingAnchor),
            glassCircle.bottomAnchor.constraint(equalTo: dismissButton.bottomAnchor),

            dismissButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: PapyrusDesignSystem.Spacing.medium),
            dismissButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -PapyrusDesignSystem.Spacing.medium),
            dismissButton.widthAnchor.constraint(equalToConstant: 36),
            dismissButton.heightAnchor.constraint(equalToConstant: 36)
        ])
    }

    private func setupBottomBar() {
        bottomBar.translatesAutoresizingMaskIntoConstraints = false
        if #unavailable(iOS 26.0) {
            bottomBar.backgroundColor = PapyrusDesignSystem.Colors.Dynamic.cardBackground
        }
        view.addSubview(bottomBar)

        configureCTAButton()
        ctaButton.isEnabled = false
        ctaButton.addAction(UIAction { [weak self] _ in
            self?.viewModel.purchaseSelectedPlan()
        }, for: .touchUpInside)
        ctaButton.translatesAutoresizingMaskIntoConstraints = false

        disclosureLabel.font = PapyrusDesignSystem.Typography.caption1()
        disclosureLabel.textColor = PapyrusDesignSystem.Colors.Dynamic.secondaryText
        disclosureLabel.textAlignment = .center
        disclosureLabel.numberOfLines = 0
        disclosureLabel.translatesAutoresizingMaskIntoConstraints = false

        setupLegalLinks()

        bottomBar.contentView.addSubview(ctaButton)
        bottomBar.contentView.addSubview(disclosureLabel)
        bottomBar.contentView.addSubview(legalStackView)

        NSLayoutConstraint.activate([
            bottomBar.leadingAnchor.constraint(equalTo: foldAvoiding.guide.leadingAnchor),
            bottomBar.trailingAnchor.constraint(equalTo: foldAvoiding.guide.trailingAnchor),
            bottomBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            ctaButton.topAnchor.constraint(equalTo: bottomBar.contentView.topAnchor, constant: PapyrusDesignSystem.Spacing.small),
            ctaButton.heightAnchor.constraint(equalToConstant: 54),

            disclosureLabel.topAnchor.constraint(equalTo: ctaButton.bottomAnchor, constant: PapyrusDesignSystem.Spacing.xSmall),
            disclosureLabel.leadingAnchor.constraint(equalTo: ctaButton.leadingAnchor),
            disclosureLabel.trailingAnchor.constraint(equalTo: ctaButton.trailingAnchor),

            legalStackView.topAnchor.constraint(equalTo: disclosureLabel.bottomAnchor, constant: PapyrusDesignSystem.Spacing.xSmall),
            legalStackView.centerXAnchor.constraint(equalTo: bottomBar.contentView.centerXAnchor),
            legalStackView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -PapyrusDesignSystem.Spacing.xSmall)
        ] + column(ctaButton, in: bottomBar.contentView.widthAnchor, centredOn: bottomBar.contentView.centerXAnchor))
    }

    private func configureCTAButton() {
        var config: UIButton.Configuration
        if #available(iOS 26.0, *) {
            config = .prominentGlass()
        } else {
            config = .filled()
        }
        config.baseBackgroundColor = PapyrusDesignSystem.Colors.Core.goldLeaf
        config.baseForegroundColor = PapyrusDesignSystem.Colors.Core.ancientInk
        config.cornerStyle = .large
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var updated = attributes
            updated.font = UIFont.systemFont(ofSize: 18, weight: .bold)
            return updated
        }
        ctaButton.configuration = config
    }

    private func setupLegalLinks() {
        documentLinks.axis = .horizontal
        documentLinks.spacing = PapyrusDesignSystem.Spacing.medium
        legalStackView.axis = .horizontal
        legalStackView.alignment = .center
        legalStackView.spacing = PapyrusDesignSystem.Spacing.medium
        legalStackView.translatesAutoresizingMaskIntoConstraints = false

        let terms = makeFooterLink(title: String(localized: "Terms of Use")) { [weak self] in
            self?.openLegalLink(LegalLinks.termsOfService)
        }
        let privacy = makeFooterLink(title: String(localized: "Privacy Policy")) { [weak self] in
            self?.openLegalLink(LegalLinks.privacyPolicy)
        }

        [terms, privacy].forEach { documentLinks.addArrangedSubview($0) }
        [restoreLink, documentLinks].forEach { legalStackView.addArrangedSubview($0) }
    }

    /// The restore link stands above the documents where the three do not fit side by side.
    private func foldLegalLinks() {
        let wide = restoreLink.intrinsicContentSize.width + PapyrusDesignSystem.Spacing.medium + documentLinks.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width
        let isFolded = wide > ctaButton.bounds.width
        guard ctaButton.bounds.width > 0, isFolded != (legalStackView.axis == .vertical) else { return }
        legalStackView.axis = isFolded ? .vertical : .horizontal
        legalStackView.spacing = isFolded ? PapyrusDesignSystem.Spacing.xSmall : PapyrusDesignSystem.Spacing.medium
    }

    /// While a campaign lowers a price, the restore link speaks to whoever has it already, so nobody pays twice.
    private func nameRestoreLink() {
        let title = viewModel.runningCampaign == nil ? Self.restoreTitle : MidgarPlanOffer.alreadyHaveIt
        restoreLink.configuration?.attributedTitle = footerTitle(title)
    }

    private func footerTitle(_ title: String) -> AttributedString {
        AttributedString(title, attributes: AttributeContainer([
            .font: PapyrusDesignSystem.Typography.caption1(),
            .foregroundColor: PapyrusDesignSystem.Colors.Dynamic.secondaryText,
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ]))
    }

    private func makeFooterLink(title: String, action: @escaping () -> Void) -> UIButton {
        var config = UIButton.Configuration.plain()
        config.attributedTitle = footerTitle(title)
        config.contentInsets = .zero
        let button = UIButton(configuration: config)
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    private func setupScrollContent() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.delegate = self
        scrollView.contentInsetAdjustmentBehavior = .always
        view.insertSubview(scrollView, belowSubview: dismissButton)

        contentStackView.axis = .vertical
        contentStackView.spacing = PapyrusDesignSystem.Spacing.large
        contentStackView.alignment = .fill
        contentStackView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStackView)

        setupHeader()
        setupFeatures()
        setupPlans()
        setupTimeline()
        setupNoPaymentLabel()
        setupALaCarteButton()

        let room = PaywallHeroRoom(
            underCloseButton: scrollView.topAnchor.constraint(equalTo: dismissButton.bottomAnchor, constant: PapyrusDesignSystem.Spacing.xSmall),
            raised: scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            contentTop: contentStackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: PapyrusDesignSystem.Spacing.small)
        )
        heroRoom = room
        NSLayoutConstraint.activate([
            room.underCloseButton,
            scrollView.leadingAnchor.constraint(equalTo: foldAvoiding.guide.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: foldAvoiding.guide.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomBar.topAnchor),

            room.contentTop,
            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            contentStackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -PapyrusDesignSystem.Spacing.large)
        ] + column(contentStackView, in: scrollView.frameLayoutGuide.widthAnchor, centredOn: scrollView.contentLayoutGuide.centerXAnchor))
    }

    /// Keeps `view` a comfortable column in the middle of a wide window, and as wide as the phone allows.
    private func column(_ view: UIView, in width: NSLayoutDimension, centredOn centre: NSLayoutXAxisAnchor) -> [NSLayoutConstraint] {
        let full = view.widthAnchor.constraint(equalTo: width, constant: -2 * PapyrusDesignSystem.Spacing.large)
        full.priority = UILayoutPriority(999)
        return [full, view.widthAnchor.constraint(lessThanOrEqualToConstant: 560), view.centerXAnchor.constraint(equalTo: centre)]
    }

    private func setupHeader() {
        titleLabel.text = viewModel.reason.title
        titleLabel.font = PapyrusDesignSystem.Typography.title1()
        titleLabel.textColor = PapyrusDesignSystem.Colors.Dynamic.primaryText
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0

        subtitleLabel.text = viewModel.subtitle
        subtitleLabel.font = PapyrusDesignSystem.Typography.body()
        subtitleLabel.textColor = PapyrusDesignSystem.Colors.Dynamic.secondaryText
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0

        let headerStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        headerStack.axis = .vertical
        headerStack.spacing = PapyrusDesignSystem.Spacing.xSmall
        raiseHero(in: headerStack, reason: viewModel.reason, journey: viewModel.journey)
        contentStackView.addArrangedSubview(headerStack)
    }

    private func setupFeatures() {
        featuresStackView.axis = .vertical
        featuresStackView.spacing = PapyrusDesignSystem.Spacing.medium

        for feature in viewModel.features {
            featuresStackView.addArrangedSubview(
                createFeatureRow(icon: feature.icon, title: feature.title, description: feature.description))
        }

        contentStackView.addArrangedSubview(featuresStackView)
    }

    private func createFeatureRow(icon: String, title: String, description: String) -> UIView {
        let container = UIView()

        let iconImageView = UIImageView(image: UIImage(systemName: icon))
        iconImageView.tintColor = PapyrusDesignSystem.Colors.goldLeaf
        iconImageView.contentMode = .scaleAspectFit
        iconImageView.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = PapyrusDesignSystem.Colors.Dynamic.primaryText

        let descLabel = UILabel()
        descLabel.text = description
        descLabel.font = UIFont.systemFont(ofSize: 14)
        descLabel.textColor = PapyrusDesignSystem.Colors.Dynamic.secondaryText
        descLabel.numberOfLines = 0

        let textStack = UIStackView(arrangedSubviews: [titleLabel, descLabel])
        textStack.axis = .vertical
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(iconImageView)
        container.addSubview(textStack)

        NSLayoutConstraint.activate([
            iconImageView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            iconImageView.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            iconImageView.widthAnchor.constraint(equalToConstant: 30),
            iconImageView.heightAnchor.constraint(equalToConstant: 30),

            textStack.leadingAnchor.constraint(equalTo: iconImageView.trailingAnchor, constant: PapyrusDesignSystem.Spacing.medium),
            textStack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            textStack.topAnchor.constraint(equalTo: container.topAnchor),
            textStack.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        return container
    }

    private func setupPlans() {
        plansStackView.axis = .vertical
        plansStackView.spacing = PapyrusDesignSystem.Spacing.small
        contentStackView.addArrangedSubview(plansStackView)

        showPlansLoadingIndicator()
    }

    private func showPlansLoadingIndicator() {
        plansStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let loadingView = UIActivityIndicatorView(style: .medium)
        loadingView.startAnimating()
        plansStackView.addArrangedSubview(loadingView)
    }

    private func setupTimeline() {
        timelineContainer.axis = .vertical
        timelineContainer.spacing = PapyrusDesignSystem.Spacing.small
        timelineContainer.isHidden = true
        contentStackView.addArrangedSubview(timelineContainer)
    }

    private func setupNoPaymentLabel() {
        noPaymentLabel.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        noPaymentLabel.textColor = PapyrusDesignSystem.Colors.Core.scarabGreen
        noPaymentLabel.textAlignment = .center
        let checkConfig = UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        let checkAttachment = NSTextAttachment()
        checkAttachment.image = UIImage(systemName: "checkmark.circle.fill", withConfiguration: checkConfig)?
            .withTintColor(PapyrusDesignSystem.Colors.Core.scarabGreen, renderingMode: .alwaysOriginal)
        let noPaymentText = NSMutableAttributedString(attachment: checkAttachment)
        noPaymentText.append(NSAttributedString(string: " " + String(localized: "No payment due now")))
        noPaymentLabel.attributedText = noPaymentText
        noPaymentLabel.isHidden = true
        contentStackView.addArrangedSubview(noPaymentLabel)
    }

    private func setupALaCarteButton() {
        for button in [oracleWisdomButton, aLaCarteButton] {
            button.isHidden = true
            button.titleLabel?.font = PapyrusDesignSystem.Typography.subheadline()
            button.titleLabel?.numberOfLines = 0
            button.titleLabel?.textAlignment = .center
            button.setTitleColor(PapyrusDesignSystem.Colors.Dynamic.secondaryText, for: .normal)
            contentStackView.addArrangedSubview(button)
        }
        aLaCarteButton.addAction(UIAction { [weak self] _ in
            self?.handleALaCarteTapped()
        }, for: .touchUpInside)
        oracleWisdomButton.addAction(UIAction { [weak self] _ in
            self?.viewModel.purchaseOracleWisdom()
        }, for: .touchUpInside)
    }

    private func bindViewModel() {
        viewModel.onPlansUpdated = { [weak self] in
            self?.rebuildPlanCards()
            self?.refreshSelectionDependentUI()
        }
        viewModel.onSelectionChanged = { [weak self] in
            self?.selectionFeedback.selectionChanged()
            self?.heroView.pulse()
            self?.refreshSelectionDependentUI()
        }
        viewModel.onALaCartePriceUpdated = { [weak self] in
            self?.refreshALaCarteButton()
        }
        viewModel.onPurchaseStateChanged = { [weak self] state in
            DispatchQueue.main.async {
                self?.handlePurchaseState(state)
            }
        }
    }

    private func rebuildPlanCards() {
        plansStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        planCardViews = viewModel.planCards.map { card in
            let cardView = PlanCardView(card: card)
            cardView.addAction(UIAction { [weak self] _ in
                self?.viewModel.select(cardView.plan)
            }, for: .touchUpInside)
            plansStackView.addArrangedSubview(cardView)
            return cardView
        }
        ctaButton.isEnabled = !planCardViews.isEmpty
        if planCardViews.isEmpty {
            showPlansUnavailableState()
        }
        nameRestoreLink()
        noteCampaignShown()
        refreshALaCarteButton()
    }

    private func showPlansUnavailableState() {
        let label = UILabel()
        label.text = String(localized: "Plans couldn't be loaded. Check your connection and try again.")
        label.font = PapyrusDesignSystem.Typography.subheadline()
        label.textColor = PapyrusDesignSystem.Colors.Dynamic.secondaryText
        label.textAlignment = .center
        label.numberOfLines = 0

        var config = UIButton.Configuration.plain()
        config.attributedTitle = AttributedString(String(localized: "Retry"), attributes: AttributeContainer([
            .font: UIFont.systemFont(ofSize: 16, weight: .semibold),
            .foregroundColor: PapyrusDesignSystem.Colors.goldLeaf
        ]))
        let retryButton = UIButton(configuration: config)
        retryButton.addAction(UIAction { [weak self] _ in
            self?.showPlansLoadingIndicator()
            self?.viewModel.loadProducts()
        }, for: .touchUpInside)

        plansStackView.addArrangedSubview(label)
        plansStackView.addArrangedSubview(retryButton)
    }

    private func refreshSelectionDependentUI() {
        for cardView in planCardViews {
            cardView.isSelected = cardView.plan == viewModel.selectedPlan
        }

        ctaButton.configuration?.title = viewModel.ctaTitle
        disclosureLabel.text = viewModel.disclosureText
        noPaymentLabel.isHidden = !viewModel.showsNoPaymentDueNow

        rebuildTimeline()
    }

    private func rebuildTimeline() {
        timelineContainer.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let steps = viewModel.timelineSteps ?? viewModel.assuranceSteps
        timelineContainer.isHidden = steps.isEmpty
        for step in steps {
            timelineContainer.addArrangedSubview(
                createFeatureRow(icon: step.icon, title: step.title, description: step.detail))
        }
    }

    private func refreshALaCarteButton() {
        applyOffer(viewModel.aLaCarteText, to: aLaCarteButton)
        applyOffer(viewModel.oracleWisdomText, to: oracleWisdomButton)
    }

    /// Shows a one-time purchase as an underlined line under the plans, or hides the button when there is none.
    private func applyOffer(_ text: String?, to button: UIButton) {
        guard let text else {
            button.isHidden = true
            return
        }
        button.isHidden = false
        let attributed = NSAttributedString(string: text, attributes: [
            .font: PapyrusDesignSystem.Typography.subheadline(),
            .foregroundColor: PapyrusDesignSystem.Colors.Dynamic.secondaryText,
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ])
        button.setAttributedTitle(attributed, for: .normal)
    }

    private func handleALaCarteTapped() {
        guard let product = viewModel.aLaCarteProduct else { return }

        if case .lockedPath = viewModel.reason,
           let beliefSystemId = product.beliefSystemId,
           let preview = pathPreviews[beliefSystemId],
           let beliefSystem = beliefSystems.first(where: { $0.id == beliefSystemId }) {
            let price = StoreManager.shared.formattedPrice(for: product) ?? "—"
            let previewView = PathPreviewView()
            previewView.configure(with: preview, beliefSystem: beliefSystem, price: price) { [weak self] _ in
                self?.pathPreviewAnimator?.dismiss(animated: true) {
                    self?.viewModel.purchaseALaCarte()
                }
            }
            pathPreviewAnimator?.present(pathPreview: previewView, from: aLaCarteButton, animated: true)
        } else {
            viewModel.purchaseALaCarte()
        }
    }

    private func handlePurchaseState(_ state: PaywallViewModel.PurchaseState) {
        switch state {
        case .idle:
            break
        case .purchasing:
            view.isUserInteractionEnabled = false
            let loadingView = UIActivityIndicatorView(style: .large)
            loadingView.center = view.center
            loadingView.startAnimating()
            view.addSubview(loadingView)
            purchaseLoadingView = loadingView
        case .success:
            purchaseLoadingView?.removeFromSuperview()
            view.isUserInteractionEnabled = true
            notificationFeedback.notificationOccurred(.success)
            celebrateOnHero(in: scrollView) { [weak self] in self?.showSuccessAndDismiss() }
        case .pending:
            purchaseLoadingView?.removeFromSuperview()
            view.isUserInteractionEnabled = true
            showPendingApprovalAndDismiss()
        case .cancelled:
            purchaseLoadingView?.removeFromSuperview()
            view.isUserInteractionEnabled = true
        case .failure(let error):
            purchaseLoadingView?.removeFromSuperview()
            view.isUserInteractionEnabled = true
            notificationFeedback.notificationOccurred(.error)
            showAlert(title: String(localized: "Purchase Failed"), message: error.localizedDescription)
        }
    }

    private func handleRestorePurchases() {
        viewModel.restore { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success(true):
                    self.notificationFeedback.notificationOccurred(.success)
                    let alert = UIAlertController(
                        title: String(localized: "Purchases Restored"),
                        message: String(localized: "Welcome back. Everything you own is unlocked again."),
                        preferredStyle: .alert
                    )
                    alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default) { _ in
                        self.dismiss(animated: true)
                    })
                    self.present(alert, animated: true)
                case .success(false):
                    self.showAlert(
                        title: String(localized: "Nothing to Restore"),
                        message: String(localized: "No previous purchases were found for this Apple Account.")
                    )
                case .failure(is CancellationError):
                    break
                case .failure(let error):
                    self.showAlert(title: String(localized: "Error"), message: error.localizedDescription)
                }
            }
        }
    }

    private func openLegalLink(_ url: URL) {
        let safariVC = SFSafariViewController(url: url)
        safariVC.preferredControlTintColor = PapyrusDesignSystem.Colors.goldLeaf
        present(safariVC, animated: true)
    }

    private func loadPathPreviews() {
        guard let url = Bundle.main.url(forResource: "path_previews", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return }

        do {
            pathPreviews = try JSONDecoder().decode([String: PathPreview].self, from: data)
        } catch {
            Diagnostics.logError(error, context: "Loading path previews", category: .content)
        }
    }

    private func loadBeliefSystems() {
        beliefSystems = DatabaseManager.shared.loadBeliefSystems()
    }

    private func showSuccessAndDismiss() {
        StoreManager.shared.refreshEntitlements { [weak self] in
            self?.showSuccessAnimation()
        }
    }

    private func showSuccessAnimation() {
        let successView = UIView()
        successView.backgroundColor = PapyrusDesignSystem.Colors.background
        successView.alpha = 0
        view.addSubview(successView)
        successView.frame = view.bounds

        let checkmark = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
        checkmark.tintColor = PapyrusDesignSystem.Colors.Core.scarabGreen
        checkmark.contentMode = .scaleAspectFit
        checkmark.translatesAutoresizingMaskIntoConstraints = false

        let label = UILabel()
        label.text = String(localized: "Welcome to the Journey")
        label.font = PapyrusDesignSystem.Typography.title2()
        label.textColor = PapyrusDesignSystem.Colors.Dynamic.primaryText
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false

        successView.addSubview(checkmark)
        successView.addSubview(label)

        NSLayoutConstraint.activate([
            checkmark.centerXAnchor.constraint(equalTo: successView.centerXAnchor),
            checkmark.centerYAnchor.constraint(equalTo: successView.centerYAnchor, constant: -40),
            checkmark.widthAnchor.constraint(equalToConstant: 80),
            checkmark.heightAnchor.constraint(equalToConstant: 80),

            label.topAnchor.constraint(equalTo: checkmark.bottomAnchor, constant: PapyrusDesignSystem.Spacing.large),
            label.centerXAnchor.constraint(equalTo: successView.centerXAnchor)
        ])

        UIView.animate(withDuration: 0.3, animations: {
            successView.alpha = 1
        }) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                self.dismiss(animated: true)
            }
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default))
        present(alert, animated: true)
    }
}
