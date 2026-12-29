import MidgarUI
import UIKit
import MidgarCore

final class DeitySelectionViewController: UIViewController, ViewLayoutConfigurable {
    
    
    
    private let headerView = UIView()
    private let grabberView = UIView()
    private let titleLabel = UILabel()
    private lazy var collectionView: UICollectionView = {
        let layout = createCompositionalLayout()
        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.delegate = self
        collectionView.backgroundColor = .clear
        collectionView.contentInsetAdjustmentBehavior = .automatic
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        return collectionView
    }()
    
    
    
    private let deities: [OracleViewModel.Deity]
    private let onSelection: ((OracleViewModel.Deity) -> Void)?
    private let currentDeity: OracleViewModel.Deity?
    var currentLayoutPreference: ViewLayoutPreference = .grid
    
    
    
    private nonisolated enum Section {
        case main
    }
    
    private lazy var dataSource = createDataSource()
    
    
    
    init(deities: [OracleViewModel.Deity], currentDeity: OracleViewModel.Deity?, onSelection: @escaping (OracleViewModel.Deity) -> Void) {
        MidgarLog.debug("[DeitySelectionViewController] Init", metadata: ["deityCount": deities.count], category: .ui)
        
        self.deities = deities
        self.currentDeity = currentDeity
        self.onSelection = onSelection
        
        super.init(nibName: nil, bundle: nil)
        
        MidgarLog.debug("[DeitySelectionViewController] Super init completed", category: .ui)
        
        
        modalPresentationStyle = .pageSheet
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    
    
    override func viewDidLoad() {
        super.viewDidLoad()
        let marks = deities.map(\.avatar)
        Task(priority: .userInitiated) { await IconProvider.warm(marks, pointSizes: [28, 22]) }
        setupUI()
        setupConstraints()
        setupLayout(for: currentLayoutPreference)
        setupNotifications()
        applySnapshot(animatingDifferences: false)
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        
        if let currentDeity = currentDeity {
            let snapshot = dataSource.snapshot()
            if let index = snapshot.itemIdentifiers.firstIndex(where: { $0.id == currentDeity.id }) {
                let indexPath = IndexPath(item: index, section: 0)
                collectionView.selectItem(at: indexPath, animated: false, scrollPosition: .centeredVertically)
            }
        }
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
    }
    
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        
        
    }
    
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        
        
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
            
            collectionView.collectionViewLayout.invalidateLayout()
            applySnapshot(animatingDifferences: false)
        }
    }
    
    
    
    private func setupUI() {
        MidgarLog.debug("[DeitySelectionViewController] setupUI started", category: .ui)
        
        
        view.backgroundColor = UIColor.Papyrus.background
        
        
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tapGesture.cancelsTouchesInView = false
        view.addGestureRecognizer(tapGesture)
        
        
        headerView.backgroundColor = UIColor.Papyrus.background
        headerView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(headerView)
        
        
        grabberView.backgroundColor = UIColor.Papyrus.aged
        grabberView.layer.cornerRadius = 2.5
        grabberView.translatesAutoresizingMaskIntoConstraints = false
        grabberView.isUserInteractionEnabled = true
        headerView.addSubview(grabberView)
        
        
        let grabberTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleGrabberTap))
        grabberView.addGestureRecognizer(grabberTapGesture)
        
        let headerPanGesture = UIPanGestureRecognizer(target: self, action: #selector(handleHeaderPan(_:)))
        headerView.addGestureRecognizer(headerPanGesture)
        
        
        titleLabel.text = String(localized: "Choose Your Divine Guide")
        titleLabel.font = PapyrusDesignSystem.Typography.serif(26, weight: .bold, textStyle: .title1)
        titleLabel.textColor = UIColor.Papyrus.primaryText
        titleLabel.textAlignment = .center
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.7
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(titleLabel)
        
        
        view.addSubview(collectionView)
    }
    
    private func setupConstraints() {
        NSLayoutConstraint.activate([
            
            headerView.topAnchor.constraint(equalTo: view.topAnchor),
            headerView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            
            
            grabberView.topAnchor.constraint(equalTo: headerView.topAnchor, constant: 8),
            grabberView.centerXAnchor.constraint(equalTo: headerView.centerXAnchor),
            grabberView.widthAnchor.constraint(equalToConstant: 36),
            grabberView.heightAnchor.constraint(equalToConstant: 5),
            
            
            titleLabel.topAnchor.constraint(equalTo: grabberView.bottomAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -20),
            titleLabel.bottomAnchor.constraint(equalTo: headerView.bottomAnchor, constant: -20),
            
            
            collectionView.topAnchor.constraint(equalTo: headerView.bottomAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }
    
    
    
    private func createCompositionalLayout() -> UICollectionViewLayout {
        let configuration = UICollectionViewCompositionalLayoutConfiguration()
        configuration.interSectionSpacing = 0
        
        return UICollectionViewCompositionalLayout(sectionProvider: { [weak self] sectionIndex, layoutEnvironment in
            guard let self = self else { return nil }
            
            if self.currentLayoutPreference == .grid {
                
                let itemSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(0.5), heightDimension: .fractionalHeight(1.0))
                let item = NSCollectionLayoutItem(layoutSize: itemSize)
                item.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
                
                let groupSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(190))
                let group = NSCollectionLayoutGroup.horizontal(layoutSize: groupSize, subitems: [item])
                
                let section = NSCollectionLayoutSection(group: group)
                section.contentInsets = NSDirectionalEdgeInsets(top: 16, leading: 8, bottom: 16, trailing: 8)
                section.interGroupSpacing = 8
                
                return section
            } else {
                
                var listConfig = UICollectionLayoutListConfiguration(appearance: .plain)
                listConfig.backgroundColor = .clear
                listConfig.showsSeparators = false
                
                let section = NSCollectionLayoutSection.list(using: listConfig, layoutEnvironment: layoutEnvironment)
                section.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 0, bottom: 20, trailing: 0)
                
                return section
            }
        }, configuration: configuration)
    }
    
    
    
    private func createDataSource() -> UICollectionViewDiffableDataSource<Section, OracleViewModel.Deity> {
        
        let gridCellRegistration = UICollectionView.CellRegistration<DeityCell, OracleViewModel.Deity> { [weak self] cell, indexPath, deity in
            cell.configure(with: deity, isSelected: deity.id == self?.currentDeity?.id)
        }
        
        
        let listCellRegistration = UICollectionView.CellRegistration<DeityCollectionListCell, OracleViewModel.Deity> { [weak self] cell, indexPath, deity in
            cell.configure(with: deity, isSelected: deity.id == self?.currentDeity?.id)
        }
        
        let dataSource = UICollectionViewDiffableDataSource<Section, OracleViewModel.Deity>(collectionView: collectionView) { [weak self] collectionView, indexPath, deity in
            guard let self = self else { return nil }
            
            if self.currentLayoutPreference == .grid {
                return collectionView.dequeueConfiguredReusableCell(using: gridCellRegistration, for: indexPath, item: deity)
            } else {
                return collectionView.dequeueConfiguredReusableCell(using: listCellRegistration, for: indexPath, item: deity)
            }
        }
        
        return dataSource
    }
    
    private func applySnapshot(animatingDifferences: Bool = true) {
        var snapshot = NSDiffableDataSourceSnapshot<Section, OracleViewModel.Deity>()
        snapshot.appendSections([.main])
        snapshot.appendItems(deities)
        dataSource.apply(snapshot, animatingDifferences: animatingDifferences)
    }
    
    
    
    private func setupNotifications() {
        // Layout preference notification removed - now automatic
    }
    

    
    
    
    func switchToLayout(_ layout: ViewLayoutPreference) {
        currentLayoutPreference = layout
        setupLayout(for: layout)
        
        
        collectionView.collectionViewLayout.invalidateLayout()
        applySnapshot(animatingDifferences: false)
        
        
        if let currentDeity = currentDeity {
            let snapshot = dataSource.snapshot()
            if let index = snapshot.itemIdentifiers.firstIndex(where: { $0.id == currentDeity.id }) {
                let indexPath = IndexPath(item: index, section: 0)
                collectionView.selectItem(at: indexPath, animated: false, scrollPosition: [])
            }
        }
    }
    
    func setupLayout(for preference: ViewLayoutPreference) {
        
        
        currentLayoutPreference = preference
    }
    
    
    
    @objc private func handleGrabberTap() {
        dismiss(animated: true)
    }
    
    @objc private func handleHeaderPan(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: view)
        
        switch gesture.state {
        case .changed:
            
            if translation.y > 0 {
                view.transform = CGAffineTransform(translationX: 0, y: translation.y)
            }
        case .ended:
            let velocity = gesture.velocity(in: view)
            
            
            if translation.y > 100 || velocity.y > 800 {
                dismiss(animated: true)
            } else {
                
                UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0, options: [], animations: {
                    self.view.transform = .identity
                })
            }
        default:
            break
        }
    }
    
    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }
}




extension DeitySelectionViewController: UICollectionViewDelegate {
    
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let selectedDeity = dataSource.itemIdentifier(for: indexPath) else { return }
        
        
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.impactOccurred()
        
        
        dismiss(animated: true) { [weak self] in
            self?.onSelection?(selectedDeity)
        }
    }
}
