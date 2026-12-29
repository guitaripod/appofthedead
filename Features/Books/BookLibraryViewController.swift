import MidgarUI
import UIKit
import AppOfTheDeadCore
import MidgarCore

final class BookLibraryViewController: UIViewController {

    private let viewModel: BookLibraryViewModel
    private var dataSource: UICollectionViewDiffableDataSource<Section, BookItem>!

    private nonisolated enum Section: CaseIterable {
        case available
        case reading
        case completed

        var title: String {
            switch self {
            case .available:
                return String(localized: "Available Books")
            case .reading:
                return String(localized: "Currently Reading")
            case .completed:
                return String(localized: "Completed")
            }
        }
    }

    private nonisolated struct BookItem: Hashable {
        let book: Book
        let progress: BookProgress?
        let isUnlocked: Bool

        func hash(into hasher: inout Hasher) {
            hasher.combine(book.id)
            hasher.combine(progress?.readingProgress ?? 0)
            hasher.combine(progress?.isCompleted ?? false)
            hasher.combine(isUnlocked)
        }

        static func == (lhs: BookItem, rhs: BookItem) -> Bool {
            return lhs.book.id == rhs.book.id &&
                   lhs.progress?.readingProgress == rhs.progress?.readingProgress &&
                   lhs.progress?.isCompleted == rhs.progress?.isCompleted &&
                   lhs.isUnlocked == rhs.isUnlocked
        }
    }


    private lazy var collectionView: UICollectionView = {
        let layout = createCompositionalLayout()
        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.delegate = self
        return collectionView
    }()

    private lazy var emptyStateView: UIView = {
        let view = UIView()
        view.isHidden = true

        let imageView = UIImageView(image: UIImage(systemName: "books.vertical"))
        imageView.tintColor = PapyrusDesignSystem.Colors.secondaryText
        imageView.contentMode = .scaleAspectFit

        let label = UILabel()
        label.text = String(localized: "No books available yet")
        label.font = PapyrusDesignSystem.Typography.body()
        label.textColor = PapyrusDesignSystem.Colors.secondaryText
        label.textAlignment = .center
        label.numberOfLines = 0

        let stackView = UIStackView(arrangedSubviews: [imageView, label])
        stackView.axis = .vertical
        stackView.spacing = 16
        stackView.alignment = .center
        stackView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(stackView)

        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalToConstant: 80),
            imageView.heightAnchor.constraint(equalToConstant: 80),

            stackView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stackView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stackView.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 40),
            stackView.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -40)
        ])

        return view
    }()


    init(viewModel: BookLibraryViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
        title = String(localized: "Library")
        tabBarItem = UITabBarItem(title: String(localized: "Library"), image: UIImage(systemName: "books.vertical"), tag: 3)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        configureDataSource()
        bindViewModel()
        viewModel.loadBooks()
        installSideBar()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        MidgarSignals.noteScreen("books", feature: true)
        installSideBar()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        viewModel.refreshBooks()

        if dataSource != nil {
            updateSnapshot()
        }
        installSideBar()
    }

    /// The foot of the vertical bar: the two shelves past the top of the list and the grid the books are shown in.
    private func installSideBar() {
        var items = [
            DuoSideBar.item(String(localized: "Layout"), symbol: isListLayout ? "square.grid.2x2" : "list.bullet", target: self, action: #selector(toggleLayoutFromSideBar))
        ]
        if !viewModel.readingBooks.isEmpty {
            items.insert(DuoSideBar.item(String(localized: "Reading"), symbol: "book.pages.fill", target: self, action: #selector(showReadingShelf), keeping: true), at: 0)
        }
        if !viewModel.completedBooks.isEmpty {
            items.insert(DuoSideBar.item(String(localized: "Finished"), symbol: "checkmark.circle.fill", target: self, action: #selector(showCompletedShelf)), at: 1)
        }
        DuoSideBar.install(items, on: self)
    }

    /// Opens a book from outside the Library, or the plans when its path is not open to this person.
    func openBook(withId id: String) {
        do {
            guard let book = try DatabaseManager.shared.getBook(by: id) else {
                MidgarLog.notice("The library has no book \(id)", category: .ui)
                return
            }
            open(book, isUnlocked: viewModel.isBookUnlocked(book))
        } catch {
            Diagnostics.logError(error, context: "Opening a book from the sidebar", category: .database)
        }
    }

    private func open(_ book: Book, isUnlocked: Bool) {
        guard isUnlocked else {
            present(PaywallViewController(reason: .lockedPath(beliefSystemId: book.beliefSystemId)), animated: true)
            return
        }
        let reader = BookReaderViewController(viewModel: BookReaderViewModel(book: book, userId: viewModel.userId))
        present(Self.readerPresentation(of: reader), animated: true)
    }

    /// A reader keeps the whole display, so its bars can carry the page's own actions at the foot of the side bar.
    private static func readerPresentation(of reader: BookReaderViewController) -> UIViewController {
        let navigation = UINavigationController(rootViewController: reader)
        navigation.setNavigationBarHidden(true, animated: false)
        navigation.modalPresentationStyle = .fullScreen
        return navigation
    }

    private var isListLayout: Bool {
        UserDefaults.standard.object(forKey: "viewLayoutPreference") as? String == "list"
    }

    @objc private func toggleLayoutFromSideBar() {
        Diagnostics.logUserAction("libraryLayoutToggled", parameters: ["layout": isListLayout ? "grid" : "list"])
        UserDefaults.standard.set(isListLayout ? "grid" : "list", forKey: "viewLayoutPreference")
        layoutPreferenceChanged()
        installSideBar()
    }

    @objc private func showReadingShelf() {
        scrollTo(section: .reading)
    }

    @objc private func showCompletedShelf() {
        scrollTo(section: .completed)
    }

    /// Brings a shelf to the top of the list, which is the trip a reader would otherwise scroll for.
    private func scrollTo(section: Section) {
        guard let index = dataSource.snapshot().sectionIdentifiers.firstIndex(of: section),
              collectionView.numberOfItems(inSection: index) > 0 else { return }
        let attributes = collectionView.layoutAttributesForSupplementaryElement(ofKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: index))
        let top = attributes?.frame.minY ?? collectionView.layoutAttributesForItem(at: IndexPath(item: 0, section: index))?.frame.minY ?? 0
        collectionView.setContentOffset(CGPoint(x: 0, y: max(0, top - collectionView.adjustedContentInset.top)), animated: true)
    }

    /// Lays the shelves out again in the layout now chosen, keeping the place the reader had scrolled to.
    @objc private func layoutPreferenceChanged() {
        UIView.performWithoutAnimation {
            let offset = collectionView.contentOffset
            collectionView.setCollectionViewLayout(createCompositionalLayout(), animated: false)
            configureDataSource()
            updateSnapshot(animatingDifferences: false)
            collectionView.contentOffset = offset
        }
    }

    private func setupUI() {
        view.backgroundColor = PapyrusDesignSystem.Colors.background
        let backdrop = UnderworldBackdropView(seed: 31)
        for subview in [backdrop, collectionView, emptyStateView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(subview)
            NSLayoutConstraint.activate([
                subview.topAnchor.constraint(equalTo: view.topAnchor),
                subview.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                subview.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                subview.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            ])
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(layoutPreferenceChanged),
            name: NSNotification.Name("ViewLayoutPreferenceChanged"),
            object: nil
        )
    }

    /// The books being read stand on wide cards, one across a phone and two across a wide window, and every other shelf
    /// shows covers, unless the person keeps the list layout, which puts every book on a card.
    private func createCompositionalLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { [weak self] index, environment in
            guard let self else { return nil }
            let shelf = dataSource.sectionIdentifier(for: index)
            let insets = AdaptiveLayoutManager.shared.contentInsets(for: environment.traitCollection)
            let width = environment.container.effectiveContentSize.width - insets.left - insets.right
            let section = showsCards(in: shelf) ? Self.cards(across: width, traits: environment.traitCollection) : Self.covers(across: width, traits: environment.traitCollection)
            section.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: insets.left, bottom: insets.bottom + 8, trailing: insets.right)
            section.boundarySupplementaryItems = [NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(52)),
                elementKind: UICollectionView.elementKindSectionHeader, alignment: .top)]
            return section
        }
    }

    private func showsCards(in shelf: Section?) -> Bool { shelf == .reading || isListLayout }

    private static func cards(across width: CGFloat, traits: UITraitCollection) -> NSCollectionLayoutSection {
        row(of: width >= 640 ? 2 : 1, across: width, height: .estimated(BookListCell.height), spacing: 12)
    }

    /// As many covers across as stand comfortably at the text size now set, never fewer than two.
    private static func covers(across width: CGFloat, traits: UITraitCollection) -> NSCollectionLayoutSection {
        let isLargeText = traits.preferredContentSizeCategory.isAccessibilityCategory
        let count = isLargeText ? max(2, Int(width / 220)) : max(3, Int(width / 150))
        let spacing: CGFloat = width >= 640 ? 24 : 16
        let cover = share(of: width, among: count, spacing: spacing)
        return row(of: count, across: width, height: .absolute(BookCoverCell.height(width: cover, traits: traits)), spacing: spacing)
    }

    private static func share(of width: CGFloat, among count: Int, spacing: CGFloat) -> CGFloat {
        ((width - spacing * CGFloat(count - 1)) / CGFloat(count)).rounded(.down)
    }

    private static func row(
        of count: Int, across width: CGFloat, height: NSCollectionLayoutDimension, spacing: CGFloat
    ) -> NSCollectionLayoutSection {
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
            widthDimension: .absolute(share(of: width, among: count, spacing: spacing)), heightDimension: height))
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: height),
            repeatingSubitem: item, count: count)
        group.interItemSpacing = .flexible(spacing)
        let section = NSCollectionLayoutSection(group: group)
        section.interGroupSpacing = spacing
        return section
    }

    private func configureDataSource() {
        let card = UICollectionView.CellRegistration<BookListCell, BookItem> { [weak self] cell, _, item in
            cell.configure(with: item.book, progress: item.progress, beliefSystem: self?.viewModel.beliefSystem(for: item.book), isUnlocked: item.isUnlocked)
        }
        let cover = UICollectionView.CellRegistration<BookCoverCell, BookItem> { [weak self] cell, _, item in
            cell.configure(with: item.book, progress: item.progress, beliefSystem: self?.viewModel.beliefSystem(for: item.book), isUnlocked: item.isUnlocked)
        }
        let heading = UICollectionView.SupplementaryRegistration<BookSectionHeaderView>(
            elementKind: UICollectionView.elementKindSectionHeader
        ) { [weak self] header, _, indexPath in
            header.configure(with: self?.dataSource.sectionIdentifier(for: indexPath.section)?.title ?? "")
        }
        dataSource = UICollectionViewDiffableDataSource<Section, BookItem>(collectionView: collectionView) { [weak self] collectionView, indexPath, item in
            guard let self else { return nil }
            return showsCards(in: dataSource.sectionIdentifier(for: indexPath.section))
                ? collectionView.dequeueConfiguredReusableCell(using: card, for: indexPath, item: item)
                : collectionView.dequeueConfiguredReusableCell(using: cover, for: indexPath, item: item)
        }
        dataSource.supplementaryViewProvider = { collectionView, _, indexPath in
            collectionView.dequeueConfiguredReusableSupplementary(using: heading, for: indexPath)
        }
    }

    private func bindViewModel() {
        viewModel.onBooksUpdate = { [weak self] in
            self?.updateSnapshot()
        }
    }

    private func updateSnapshot(animatingDifferences: Bool = true) {
        var snapshot = NSDiffableDataSourceSnapshot<Section, BookItem>()

        let readingBooks = viewModel.readingBooks
            .sorted { $0.progress.readingProgress > $1.progress.readingProgress }
            .map { BookItem(book: $0.book, progress: $0.progress, isUnlocked: $0.isUnlocked) }
        if !readingBooks.isEmpty {
            snapshot.appendSections([.reading])
            snapshot.appendItems(readingBooks, toSection: .reading)
        }

        let completedBooks = viewModel.completedBooks.map { BookItem(book: $0.book, progress: $0.progress, isUnlocked: $0.isUnlocked) }
        if !completedBooks.isEmpty {
            snapshot.appendSections([.completed])
            snapshot.appendItems(completedBooks, toSection: .completed)
        }

        let availableBooks = viewModel.availableBooks.map { book in
            BookItem(book: book, progress: nil, isUnlocked: viewModel.isBookUnlocked(book))
        }
        if !availableBooks.isEmpty {
            snapshot.appendSections([.available])
            snapshot.appendItems(availableBooks, toSection: .available)
        }

        emptyStateView.isHidden = !snapshot.itemIdentifiers.isEmpty

        let shouldAnimate = animatingDifferences && !collectionView.isDragging && !collectionView.isDecelerating
        dataSource.apply(snapshot, animatingDifferences: shouldAnimate)
    }
}

extension BookLibraryViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let bookItem = dataSource.itemIdentifier(for: indexPath) else { return }
        open(bookItem.book, isUnlocked: bookItem.isUnlocked)
    }
}

/// The name of a shelf over its books.
private final class BookSectionHeaderView: UICollectionReusableView {
    private let titleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        titleLabel.font = PapyrusDesignSystem.Typography.serif(22, weight: .bold, textStyle: .title2)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = PapyrusDesignSystem.Colors.primaryText
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(with title: String) {
        titleLabel.text = title
    }
}

extension BookLibraryViewController: DuoSideBarHost {
    func refreshDuoSideBar() { installSideBar() }
}
