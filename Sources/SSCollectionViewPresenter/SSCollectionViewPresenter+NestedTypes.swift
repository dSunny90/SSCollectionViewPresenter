//
//  SSCollectionViewPresenter+NestedTypes.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2021/04/24.
//

import UIKit

// MARK: - Nested Types

extension SSCollectionViewPresenter {
    /// A closure invoked during scrolling for each section that has it
    /// installed, mirroring
    /// `NSCollectionLayoutSection.visibleItemsInvalidationHandler`.
    ///
    /// Use this to drive scroll-driven animations (parallax, fade, scale,
    /// snap indicators, etc.) on visible items in a compositional layout
    /// section.
    ///
    /// - Parameters:
    ///   - visibleItems: The currently visible layout items.
    ///   - contentOffset: The section's current content offset.
    ///   - environment: The current layout environment.
    @available(iOS 13.0, *)
    public typealias VisibleItemsInvalidationHandler =
        ([NSCollectionLayoutVisibleItem], CGPoint, NSCollectionLayoutEnvironment) -> Void

    /// Defines the layout type for the collection view.
    public enum LayoutKind {
        /// Standard flow layout with manual sizing.
        case flow

        /// Compositional layout with optional configuration.
        case compositional(CompositionalLayoutConfig? = nil)

        /// List layout with table view-like appearance (iOS 14+).
        case list(ListLayoutConfig? = nil)
    }

    /// Defines the data source implementation mode.
    public enum DataSourceMode {
        /// Classic data source using delegate callbacks.
        case traditional

        /// Modern diffable data source (iOS 13+).
        case diffable
    }

    // MARK: - CompositionalLayoutConfig

    /// Configuration for building a `UICollectionViewCompositionalLayout`.
    ///
    /// Provides a simplified way to create compositional layouts with
    /// common patterns like multi-column grids and horizontal scrolling sections.
    ///
    /// ## Sizing Modes
    ///
    /// | Mode | Behavior |
    /// |------|----------|
    /// | `.uniform(columns:width:height:)` | All items share the same size.|
    /// | `.dynamic` | Each cell determines its own size. |
    @MainActor
    public struct CompositionalLayoutConfig {
        static let defaultItemLength: CGFloat = 50

        /// Section configurations for each section in the collection view.
        public var sections: [SSCompositionalLayoutSection]

        /// - Parameter sections: One configuration per section, in order.
        public init(sections: [SSCompositionalLayoutSection]) {
            self.sections = sections
        }

        /// Creates a `UICollectionViewCompositionalLayout`
        /// from the configuration.
        ///
        /// - Parameter viewModelProvider: A closure that returns the current
        ///   view model. Used only for `.dynamic` sections to query
        ///   `CellInfo.size(constrainedTo:)` at layout time.
        /// - Returns: A configured compositional layout instance.
        @available(iOS 13.0, *)
        func makeLayout(
            viewModelProvider: @escaping @MainActor () -> SSCollectionViewModel? = { nil },
            visibleItemsInvalidationHandlerProvider: @escaping @MainActor (Int) -> VisibleItemsInvalidationHandler? = { _ in nil }
        ) -> UICollectionViewCompositionalLayout {
            return UICollectionViewCompositionalLayout { idx, environment in
                guard let config = self.sections[safe: idx],
                      let sectionInfo = viewModelProvider()?[safe: idx]
                else { return nil }

                let containerSize = environment.container.contentSize
                let invalidationHandler = visibleItemsInvalidationHandlerProvider(idx)

                let group: NSCollectionLayoutGroup

                switch config.itemSize {
                case .uniform(let columns, let fixedWidth, let height):
                    // uniform -- all items same size
                    group = Self.makeUniformGroup(
                        config: config,
                        columns: columns,
                        fixedWidth: fixedWidth,
                        height: height,
                        itemSpacing: config.itemSpacing ?? sectionInfo.minimumInteritemSpacing ?? 0
                    )

                case .dynamic:
                    // dynamic -- each cell provides its own size.
                    let cellSizes: [CGSize?] = sectionInfo.items.map {
                        $0.size(constrainedTo: containerSize)
                    }

                    let subitems = cellSizes.map { size in
                        let w: NSCollectionLayoutDimension
                        let h: NSCollectionLayoutDimension

                        if let size = size {
                            w = .absolute(size.width)
                            h = .absolute(size.height)
                        } else {
                            if config.direction == .horizontal {
                                w = .estimated(Self.defaultItemLength)
                                h = .fractionalHeight(1.0)
                            } else {
                                w = .fractionalWidth(1.0)
                                h = .estimated(Self.defaultItemLength)
                            }
                        }

                        return NSCollectionLayoutItem(
                            layoutSize: NSCollectionLayoutSize(
                                widthDimension: w,
                                heightDimension: h
                            )
                        )
                    }

                    let groupSize: NSCollectionLayoutSize
                    if config.direction == .horizontal {
                        let w = cellSizes.first.flatMap {
                            $0?.width
                        } ?? containerSize.width
                        groupSize = NSCollectionLayoutSize(
                            widthDimension: .estimated(w),
                            heightDimension: .fractionalHeight(1.0)
                        )
                        group = NSCollectionLayoutGroup.horizontal(
                            layoutSize: groupSize,
                            subitems: subitems
                        )
                    } else {
                        let h = cellSizes.first.flatMap {
                            $0?.height
                        } ?? containerSize.height
                        groupSize = NSCollectionLayoutSize(
                            widthDimension: .fractionalWidth(1.0),
                            heightDimension: .estimated(h)
                        )
                        group = NSCollectionLayoutGroup.vertical(
                            layoutSize: groupSize,
                            subitems: subitems
                        )
                    }
                }

                // Apply spacing/insets/supplementaries on the section.
                return Self.configureSection(
                    group: group,
                    config: config,
                    sectionInfo: sectionInfo,
                    containerSize: containerSize,
                    visibleItemsInvalidationHandler: invalidationHandler
                )
            }
        }

        // MARK: - Uniform Group Builder

        @available(iOS 13.0, *)
        private static func makeUniformGroup(
            config: SSCompositionalLayoutSection,
            columns: Int,
            fixedWidth: CGFloat?,
            height: CGFloat?,
            itemSpacing: CGFloat
        ) -> NSCollectionLayoutGroup {
            // Item width
            let width: NSCollectionLayoutDimension
            if let fixedWidth = fixedWidth {
                width = .absolute(fixedWidth)
            } else {
                width = .fractionalWidth(1 / CGFloat(columns))
            }

            // Item height
            let heightDimension: NSCollectionLayoutDimension
            if #available(iOS 17.0, *), config.isUniformAcrossSiblings {
                let estimate = config.uniformEstimatedHeight ?? height ?? Self.defaultItemLength
                heightDimension = .uniformAcrossSiblings(estimate: estimate)
            } else if let h = height {
                heightDimension = .absolute(h)
            } else {
                heightDimension = .estimated(Self.defaultItemLength)
            }

            let itemSize = NSCollectionLayoutSize(
                widthDimension: width,
                heightDimension: heightDimension
            )
            let item = NSCollectionLayoutItem(layoutSize: itemSize)

            // Group height
            let groupHeight: NSCollectionLayoutDimension
            if #available(iOS 17.0, *), config.isUniformAcrossSiblings {
                let estimate = config.uniformEstimatedHeight ?? height ?? Self.defaultItemLength
                groupHeight = .estimated(estimate)
            } else if let h = height {
                groupHeight = .absolute(h)
            } else {
                groupHeight = .estimated(Self.defaultItemLength)
            }

            // `count:` below divides the group evenly, so a fixed item width
            // needs a group that is exactly as wide as its items.
            let groupWidth: NSCollectionLayoutDimension
            if let fixedWidth = fixedWidth {
                groupWidth = .absolute(fixedWidth * CGFloat(columns) + itemSpacing * CGFloat(columns - 1))
            } else {
                groupWidth = .fractionalWidth(1.0)
            }

            let groupSize = NSCollectionLayoutSize(
                widthDimension: groupWidth,
                heightDimension: groupHeight
            )

            // Columns are laid out side by side in both directions.
            if config.direction == .horizontal || columns > 1 {
                return .horizontal(layoutSize: groupSize,
                                   subitem: item,
                                   count: columns)
            } else {
                return .vertical(layoutSize: groupSize,
                                 subitem: item,
                                 count: columns)
            }
        }

        @available(iOS 13.0, *)
        private static func configureSection(
            group: NSCollectionLayoutGroup,
            config: SSCompositionalLayoutSection,
            sectionInfo: SSCollectionViewModel.SectionInfo?,
            containerSize: CGSize,
            visibleItemsInvalidationHandler: VisibleItemsInvalidationHandler?
        ) -> NSCollectionLayoutSection {
            // interItemSpacing on the group.
            if let spacing = config.itemSpacing ?? sectionInfo?.minimumInteritemSpacing {
                group.interItemSpacing = .fixed(spacing)
            }

            let section = NSCollectionLayoutSection(group: group)

            // interGroupSpacing.
            if let lineSpacing = config.lineSpacing ?? sectionInfo?.minimumLineSpacing {
                section.interGroupSpacing = lineSpacing
            }

            // contentInsets.
            if let inset = config.sectionInset ?? sectionInfo?.sectionInset {
                section.contentInsets = NSDirectionalEdgeInsets(
                    top: inset.top,
                    leading: inset.left,
                    bottom: inset.bottom,
                    trailing: inset.right
                )
            }

            section.orthogonalScrollingBehavior = .init(
                rawValue: config.scrolling?.rawValue ?? 0
            ) ?? .none

            // iOS 17+: orthogonalScrollingProperties for fine-tuning
            // deceleration rate and bounce behavior.
            if #available(iOS 17.0, *),
               let properties = config.orthogonalScrollingProperties {
                section.orthogonalScrollingProperties.decelerationRate = .init(rawValue: properties.decelerationRateValue)
                section.orthogonalScrollingProperties.bounce = .init(rawValue: properties.bounce.rawValue) ?? .automatic
            }

            // Header / footer boundary supplementary items, sized via
            // the SectionInfo's header/footer `size(constrainedTo:)`.
            var supplementaries = [NSCollectionLayoutBoundarySupplementaryItem]()
            if let header = sectionInfo?.header {
                supplementaries.append(
                    Self.makeBoundarySupplementaryItem(
                        size: header.size(constrainedTo: containerSize) ?? .zero,
                        elementKind: UICollectionView.elementKindSectionHeader,
                        alignment: .top
                    )
                )
            }
            if let footer = sectionInfo?.footer {
                supplementaries.append(
                    Self.makeBoundarySupplementaryItem(
                        size: footer.size(constrainedTo: containerSize) ?? .zero,
                        elementKind: UICollectionView.elementKindSectionFooter,
                        alignment: .bottom
                    )
                )
            }
            if !supplementaries.isEmpty {
                section.boundarySupplementaryItems = supplementaries
            }

            // iOS 16+: supplementaryContentInsetsReference replaces
            // the deprecated supplementariesFollowContentInsets.
            if #available(iOS 16.0, *) {
                switch config.contentInsetsReference {
                case .automatic:
                    break
                case .none:
                    section.supplementaryContentInsetsReference = .none
                case .safeArea:
                    section.supplementaryContentInsetsReference = .safeArea
                case .layoutMargins:
                    section.supplementaryContentInsetsReference = .layoutMargins
                }
            } else {
                // Fallback: map .none -> false, everything else -> true
                // (best approximation on iOS 13–15).
                section.supplementariesFollowContentInsets =
                    config._supplementariesFollowContentInsets
                    ?? (config.contentInsetsReference != .none)
            }

            // Per-section scroll-driven invalidation (animations, parallax, ...)
            if let handler = visibleItemsInvalidationHandler {
                section.visibleItemsInvalidationHandler = handler
            }

            return section
        }

        @available(iOS 13.0, *)
        private static func makeBoundarySupplementaryItem(
            size: CGSize,
            elementKind: String,
            alignment: NSRectAlignment
        ) -> NSCollectionLayoutBoundarySupplementaryItem {
            let width: NSCollectionLayoutDimension =
                size.width > 0 ? .absolute(size.width) : .fractionalWidth(1.0)
            let height: NSCollectionLayoutDimension =
                size.height > 0 ? .absolute(size.height) : .estimated(Self.defaultItemLength)
            return NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: NSCollectionLayoutSize(
                    widthDimension: width,
                    heightDimension: height
                ),
                elementKind: elementKind,
                alignment: alignment
            )
        }
    }

    // MARK: - ListLayoutConfig

    /// Configuration for list-style collection view layouts (iOS 14+).
    ///
    /// Creates a `UICollectionViewCompositionalLayout` using
    /// `UICollectionLayoutListConfiguration` for UITableView-like appearance.
    ///
    /// # Example
    /// ```swift
    /// let config = SSCollectionViewPresenter.ListLayoutConfig(
    ///     appearance: .insetGrouped,
    ///     showsSeparators: true,
    ///     headerMode: .supplementary
    /// )
    /// collectionView.ss.setupPresenter(layoutKind: .list(config))
    /// ```
    @MainActor
    public struct ListLayoutConfig {
        /// The visual style of the list.
        public enum Appearance: Int {
            case plain = 0
            case grouped = 1
            case insetGrouped = 2
            case sidebar = 3
            case sidebarPlain = 4
        }

        /// Header display mode for list sections.
        public enum HeaderMode: Int {
            case none = 0
            case supplementary = 1
            case firstItemInSection = 2
        }

        /// Footer display mode for list sections.
        public enum FooterMode: Int {
            case none = 0
            case supplementary = 1
        }

        /// The visual style of the list.
        public var appearance: Appearance

        /// Whether to show separators between items.
        public var showsSeparators: Bool

        /// How section headers are displayed.
        public var headerMode: HeaderMode

        /// How section footers are displayed.
        public var footerMode: FooterMode

        /// Background color for the list section.
        public var backgroundColor: UIColor?

        /// Provider for leading swipe actions on items.
        public var leadingSwipeActionsConfigurationProvider: ((IndexPath) -> UISwipeActionsConfiguration?)?

        /// Provider for trailing swipe actions on items.
        public var trailingSwipeActionsConfigurationProvider: ((IndexPath) -> UISwipeActionsConfiguration?)?

        /// The default separator configuration for the list (iOS 14.5+).
        @available(iOS 14.5, *)
        public var separatorConfiguration: UIListSeparatorConfiguration {
            get {
                (_separatorConfiguration as? UIListSeparatorConfiguration)
                    ?? UIListSeparatorConfiguration(listAppearance: {
                        switch appearance {
                        case .plain:        return .plain
                        case .grouped:      return .grouped
                        case .insetGrouped: return .insetGrouped
                        case .sidebar:      return .sidebar
                        case .sidebarPlain: return .sidebarPlain
                        }
                    }())
            }
            set { _separatorConfiguration = newValue }
        }

        /// Per-item separator configuration handler (iOS 14.5+).
        @available(iOS 14.5, *)
        public var itemSeparatorHandler: ((IndexPath, UIListSeparatorConfiguration) -> UIListSeparatorConfiguration)? {
            get { _itemSeparatorHandler as? (IndexPath, UIListSeparatorConfiguration) -> UIListSeparatorConfiguration }
            set { _itemSeparatorHandler = newValue }
        }

        /// The top padding between the header and the first item in each section (iOS 15+).
        ///
        /// Set to `0` to remove the default padding that UIKit adds above the first item.
        @available(iOS 15.0, *)
        public var headerTopPadding: CGFloat? {
            get { _headerTopPadding }
            set { _headerTopPadding = newValue }
        }

        private var _separatorConfiguration: Any?
        private var _itemSeparatorHandler: Any?
        private var _headerTopPadding: CGFloat?

        public init(
            appearance: Appearance = .plain,
            showsSeparators: Bool = true,
            headerMode: HeaderMode = .none,
            footerMode: FooterMode = .none,
            backgroundColor: UIColor? = nil,
            leadingSwipeActionsConfigurationProvider: ((IndexPath) -> UISwipeActionsConfiguration?)? = nil,
            trailingSwipeActionsConfigurationProvider: ((IndexPath) -> UISwipeActionsConfiguration?)? = nil
        ) {
            self.appearance = appearance
            self.showsSeparators = showsSeparators
            self.headerMode = headerMode
            self.footerMode = footerMode
            self.backgroundColor = backgroundColor
            self.leadingSwipeActionsConfigurationProvider = leadingSwipeActionsConfigurationProvider
            self.trailingSwipeActionsConfigurationProvider = trailingSwipeActionsConfigurationProvider
        }

        /// Creates a `UICollectionViewCompositionalLayout` with list configuration.
        @available(iOS 14.0, *)
        func makeLayout() -> UICollectionViewCompositionalLayout {
            let uiAppearance: UICollectionLayoutListConfiguration.Appearance
            switch appearance {
            case .plain:        uiAppearance = .plain
            case .grouped:      uiAppearance = .grouped
            case .insetGrouped: uiAppearance = .insetGrouped
            case .sidebar:      uiAppearance = .sidebar
            case .sidebarPlain: uiAppearance = .sidebarPlain
            }

            var config = UICollectionLayoutListConfiguration(appearance: uiAppearance)
            config.showsSeparators = showsSeparators
            config.backgroundColor = backgroundColor
            config.leadingSwipeActionsConfigurationProvider = leadingSwipeActionsConfigurationProvider
            config.trailingSwipeActionsConfigurationProvider = trailingSwipeActionsConfigurationProvider

            switch headerMode {
            case .none:                 config.headerMode = .none
            case .supplementary:        config.headerMode = .supplementary
            case .firstItemInSection:   config.headerMode = .firstItemInSection
            }

            switch footerMode {
            case .none:             config.footerMode = .none
            case .supplementary:    config.footerMode = .supplementary
            }

            if #available(iOS 14.5, *) {
                if let separatorConfig = _separatorConfiguration as? UIListSeparatorConfiguration {
                    config.separatorConfiguration = separatorConfig
                }
                if let handler = _itemSeparatorHandler as? ((IndexPath, UIListSeparatorConfiguration) -> UIListSeparatorConfiguration) {
                    config.itemSeparatorHandler = handler
                }
            }

            if #available(iOS 15.0, *) {
                if let headerTopPadding = _headerTopPadding {
                    config.headerTopPadding = headerTopPadding
                }
            }

            return UICollectionViewCompositionalLayout.list(using: config)
        }
    }

    // MARK: - DiffableSupportCore

    /// The internal core that manages all diffable data source operations
    /// for ``SSCollectionViewPresenter``.
    ///
    /// ## Responsibilities
    /// - Creates and owns the `UICollectionViewDiffableDataSource`
    /// - Builds, stores, and applies `NSDiffableDataSourceSnapshot` instances
    /// - Configures cell and supplementary view provider closures
    /// - Manages iOS 14+ section snapshots
    ///
    /// ## Lifecycle
    /// 1. Instantiated in ``SSCollectionViewPresenter/init`` when
    ///    ``DataSourceMode/diffable`` is selected.
    /// 2. ``configureDiffableDataSource(in:anyActionHandler:)`` sets up the
    ///    data source and its providers.
    /// 3. On every view model update, ``updateSnapshot(with:)`` followed by
    ///    ``applySnapshot(animated:)`` pushes the changes to the collection view.
    ///
    /// ## Thread Safety
    /// All APIs must be called on the main thread.
    /// `UICollectionViewDiffableDataSource.apply` uses the main queue internally,
    /// but snapshot construction is performed synchronously.
    @available(iOS 13.0, *)
    @MainActor
    internal class DiffableSupportCore {
        /// Back-reference to the owning presenter. Set during configuration.
        internal weak var presenter: SSCollectionViewPresenter?

        /// The `UICollectionViewDiffableDataSource` instance.
        ///
        /// Created during ``configureDiffableDataSource(in:anyActionHandler:)``
        /// and owns the cell provider and supplementary view provider closures.
        /// `nil` until initial configuration is complete.
        private var dataSource: UICollectionViewDiffableDataSource<SectionInfo, CellInfo>?

        /// The current `NSDiffableDataSourceSnapshot` managed by this core.
        ///
        /// Rebuilt from the view model each time ``updateSnapshot(with:)``
        /// is called, then applied to the data source via
        /// ``applySnapshot(animated:)`` or the iOS 14+
        /// ``applySectionSnapshot(_:to:animated:)``.
        /// Also used by the supplementary view provider to look up section
        /// headers and footers.
        private var snapshot: NSDiffableDataSourceSnapshot<SectionInfo, CellInfo>?

        /// Kept items with new contents, reconfigured on the next apply.
        private var itemsToReconfigure: Set<CellInfo> = []

        /// The header or footer data each supplementary view shows.
        private let shownSupplementaryInfos = NSMapTable<UICollectionReusableView, ReusableViewInfo>.weakToWeakObjects()

        // MARK: - Reorder Page Cache
        private var isReorderingTransaction: Bool = false
        private var cachedPage: Int?
        private var cachedHasNext: Bool?
        private var cachedPageSectionCounts: [(page: Int, count: Int)]?

        /// Creates the diffable data source and attaches it to the
        /// collection view.
        ///
        /// Called once from
        /// ``SSCollectionViewPresenter/configureDataSource()``
        /// when the data source mode is ``DataSourceMode/diffable``.
        ///
        /// ## Cell Provider Behavior
        /// 1. Dequeues the cell with the reuse identifier registered for
        ///    `CellInfo.binderType`.
        /// 2. Calls `CellInfo.apply(to:)` to bind data to the cell.
        /// 3. Attaches `actionHandler` if the cell conforms to
        ///    `EventForwardingProvider`.
        /// 4. Evaluates `shouldLoadNextPage()` to trigger pagination
        ///    when needed.
        ///
        /// ## Supplementary View Provider Behavior
        /// - Resolves `header` / `footer` from the snapshot's section
        ///   identifiers.
        /// - Falls back to `dequeueDefaultSupplementaryView` when no
        ///   data exists.
        ///
        /// - Parameters:
        ///   - collectionView: The collection view to bind the data
        ///     source to.
        ///   - actionHandler: Optional handler for forwarding cell
        ///     events.
        internal func configureDiffableDataSource(
            in collectionView: UICollectionView,
            anyActionHandler actionHandler: AnyActionHandlingProvider? = nil
        ) {
            let aDataSource = UICollectionViewDiffableDataSource<SectionInfo, CellInfo>(collectionView: collectionView) { cv, indexPath, item in
                defer {
                    if cv.presenter?.shouldLoadNextPage() ?? false {
                        if let viewModel = cv.presenter?.viewModel {
                            cv.presenter?.isLoadingNextPage = true
                            cv.presenter?.nextRequestBlock?(viewModel)
                        }
                    }
                }

                let id = cv.reuseIdentifier(forCell: item.binderType)
                let cell = cv.dequeueReusableCell(withReuseIdentifier: id, for: indexPath)
                item.apply(to: cell)

                if let actionClosure = item.actionClosure {
                    cell.actionClosure = { [weak cell] actionName, input in
                        guard let cell = cell else { return }
                        actionClosure(cell.indexPath ?? indexPath, cell, actionName, input)
                    }
                } else {
                    cell.actionClosure = nil
                }

                if let actionHandler = actionHandler,
                   let aCell = cell as? (UIView & EventForwardingProvider)
                {
                    actionHandler.attach(to: aCell)
                }

                return cell
            }

            aDataSource.supplementaryViewProvider = { [weak self] cv, kind, indexPath in
                guard let self, let snapshot = self.snapshot
                else { return cv.dequeueDefaultSupplementaryView(ofKind: kind, for: indexPath) }

                let section = snapshot.sectionIdentifiers[indexPath.section]
                let item: ReusableViewInfo?

                switch kind {
                case UICollectionView.elementKindSectionHeader:
                    item = section.header
                case UICollectionView.elementKindSectionFooter:
                    item = section.footer
                default:
                    item = nil
                }

                guard let item = item else { return cv.dequeueDefaultSupplementaryView(ofKind: kind, for: indexPath)}

                let id = cv.reuseIdentifier(forSupplementaryView: item.binderType, ofKind: kind)
                let view = cv.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: id, for: indexPath)
                self.configure(view, with: item, section: indexPath.section)

                if let actionHandler = actionHandler,
                   let aView = view as? (UIView & EventForwardingProvider)
                {
                    actionHandler.attach(to: aView)
                }

                return view
            }
            self.dataSource = aDataSource
        }

        /// Builds a new snapshot from the given view model and stores it
        /// internally.
        ///
        /// This method **does not** apply the snapshot to the data source.
        /// Call ``applySnapshot(animated:)`` separately to push the changes.
        ///
        /// Automatically invoked from
        /// ``SSCollectionViewPresenter/viewModel``'s `didSet`, so external
        /// callers typically do not need to call this directly.
        ///
        /// - Parameter viewModel: The view model whose sections and items
        ///   will be converted into a snapshot.
        internal func updateSnapshot(with viewModel: SSCollectionViewModel) {
            var snapshot = NSDiffableDataSourceSnapshot<SectionInfo, CellInfo>()
            for section in viewModel.sections {
                snapshot.appendSections([section])
                if !section.isCollapsed {
                    snapshot.appendItems(section.items, toSection: section)
                }
            }
            self.snapshot = snapshot
        }

        /// Applies the stored snapshot to the data source.
        ///
        /// No-op if ``updateSnapshot(with:)`` has not been called yet
        /// (i.e., `snapshot` is `nil`).
        ///
        /// When `animated` is `true`, UIKit automatically animates
        /// insertions, deletions, and moves.
        /// Pass `false` for the initial data load to avoid unnecessary
        /// animation.
        ///
        /// - Parameters:
        ///   - animated: Whether to animate the diff-based changes.
        ///   - completion: Called after the snapshot is applied.
        internal func applySnapshot(animated: Bool, completion: (() -> Void)? = nil) {
            guard let snapshot = snapshot else { return }
            dataSource?.apply(reconfiguringKeptItems(in: snapshot), animatingDifferences: animated) { [weak presenter = self.presenter] in
                completion?()
                guard let presenter else { return }
                presenter.performPagingSetupIfNeeded()
            }
            updateShownSupplementaryViews()
        }

        /// Applies an independent section snapshot for a specific
        /// section (iOS 14+).
        ///
        /// Replaces only the items in the target section without
        /// rebuilding the full snapshot. Other sections remain unchanged.
        ///
        /// - Parameters:
        ///   - items: The `CellInfo` items to include in the section
        ///     snapshot.
        ///   - section: The target section identifier (`SectionInfo`).
        ///   - animated: Whether to animate the changes.
        @available(iOS 14.0, *)
        internal func applySectionSnapshot(
            _ items: [CellInfo],
            to section: SectionInfo,
            animated: Bool
        ) {
            var sectionSnapshot = NSDiffableDataSourceSectionSnapshot<CellInfo>()
            sectionSnapshot.append(items)
            dataSource?.apply(sectionSnapshot, to: section, animatingDifferences: animated) { [weak presenter = self.presenter] in
                guard let presenter else { return }
                presenter.performPagingSetupIfNeeded()
            }
            if let dataSource, !itemsToReconfigure.isEmpty {
                dataSource.apply(reconfiguringKeptItems(in: dataSource.snapshot()), animatingDifferences: false)
            }
        }

        /// Configures reordering handlers on the diffable data source (iOS 14+).
        ///
        /// Wires up `canReorderItem` and `didReorder` on
        /// `UICollectionViewDiffableDataSource` so that drag & drop
        /// reordering works correctly with snapshots.
        ///
        /// - Parameter canDragItemBlock: Optional closure to check per-item
        ///   drag eligibility by index path.
        @available(iOS 14.0, *)
        internal func configureReorderingHandlers(
            canDragItem: ((CellInfo) -> Bool)?,
            willReorder: (([(indexPath: IndexPath, cellInfo: CellInfo)]) -> Void)?,
            didReorder: (([(indexPath: IndexPath, cellInfo: CellInfo)], IndexPath) -> Void)?
        ) {
            guard let dataSource else { return }

            dataSource.reorderingHandlers.canReorderItem = canDragItem ?? { _ in true }
            dataSource.reorderingHandlers.willReorder = { [weak self] transaction in
                guard let self else { return }

                let movingItems: [(indexPath: IndexPath, cellInfo: CellInfo)] =
                    transaction.sectionTransactions.flatMap { sectionTransaction in
                        sectionTransaction.difference.compactMap { change in
                            guard case let .insert(_, item, _) = change,
                                  let source = self.indexPath(of: item, in: transaction.initialSnapshot)
                            else { return nil }

                            return (indexPath: source, cellInfo: item)
                        }
                    }

                guard !movingItems.isEmpty else { return }

                // Cache pagination state at the beginning of a reorder transaction
                if self.isReorderingTransaction == false {
                    self.cachedPage = self.presenter?.viewModel?.page
                    self.cachedHasNext = self.presenter?.viewModel?.hasNext
                    if let pageMap = self.presenter?.viewModel?.pageMap, !pageMap.isEmpty {
                        let orderedPages = pageMap.keys.sorted()
                        self.cachedPageSectionCounts = orderedPages.map {
                            (page: $0, count: pageMap[$0]?.count ?? 0)
                        }
                    } else {
                        self.cachedPageSectionCounts = nil
                    }
                    self.isReorderingTransaction = true
                }

                willReorder?(movingItems)
            }

            dataSource.reorderingHandlers.didReorder = { [weak self] transaction in
                guard let self else { return }

                let movingItems: [(indexPath: IndexPath, cellInfo: CellInfo)] =
                    transaction.sectionTransactions.flatMap { sectionTransaction in
                        sectionTransaction.difference.compactMap { change in
                            guard case let .insert(_, item, _) = change,
                                  let source = self.indexPath(of: item, in: transaction.initialSnapshot)
                            else {
                                return nil
                            }

                            return (indexPath: source, cellInfo: item)
                        }
                    }

                guard !movingItems.isEmpty else { return }

                self.applyViewModel(from: transaction.finalSnapshot)
                // Sizes were computed before the view model had the new order.
                self.presenter?.collectionView?.collectionViewLayout.invalidateLayout()

                // Mark transaction end; cache will be consumed in applyViewModel
                self.isReorderingTransaction = false

                let destinationIndexPaths: [IndexPath] = movingItems.compactMap {
                    self.indexPath(of: $0.cellInfo, in: transaction.finalSnapshot)
                }

                guard let destination = destinationIndexPaths.sorted(by: {
                    if $0.section != $1.section {
                        return $0.section < $1.section
                    }
                    return $0.item < $1.item
                }).first else {
                    return
                }

                didReorder?(movingItems, destination)
            }
        }

        // MARK: - iOS 15+ Reconfigure Items

        /// Reconfigures cells for the given item identifiers without reloading.
        ///
        /// This updates cell content without recreating the cell,
        /// providing better performance than `reloadItems`.
        ///
        /// - Parameter identifiers: The cell info identifiers to reconfigure.
        @available(iOS 15.0, *)
        internal func reconfigureItems(_ identifiers: [CellInfo]) {
            guard let snapshot = snapshot else { return }
            let shownItems = identifiers.filter { snapshot.indexOfItem($0) != nil }
            guard !shownItems.isEmpty else { return }
            var currentSnapshot = reconfiguringKeptItems(in: snapshot)
            currentSnapshot.reconfigureItems(shownItems)
            dataSource?.apply(currentSnapshot, animatingDifferences: false)
            updateShownSupplementaryViews()
        }

        // MARK: - iOS 15+ Apply Snapshot Using Reload Data

        /// Applies the current snapshot without diffing, using a full reload.
        ///
        /// Use this for initial data loads or large batch updates where
        /// animation is not needed.
        @available(iOS 15.0, *)
        internal func applySnapshotUsingReloadData() {
            guard let snapshot = snapshot else { return }
            itemsToReconfigure.removeAll()
            dataSource?.applySnapshotUsingReloadData(snapshot) { [weak presenter = self.presenter] in
                guard let presenter else { return }
                presenter.performPagingSetupIfNeeded()
            }
        }

        // MARK: - Supplementary Views

        private func configure(_ view: UICollectionReusableView, with info: ReusableViewInfo, section: Int) {
            info.apply(to: view)
            if let actionClosure = info.actionClosure {
                view.actionClosure = { [weak view] actionName, input in
                    guard let view = view else { return }
                    actionClosure(view.sectionIndex ?? section, view, actionName, input)
                }
            } else {
                view.actionClosure = nil
            }
            shownSupplementaryInfos.setObject(info, forKey: view)
        }

        /// Configures the visible headers and footers whose data changed.
        ///
        /// A diffable data source does not ask again for the supplementary
        /// views of a section it considers unchanged.
        private func updateShownSupplementaryViews() {
            guard let collectionView = presenter?.collectionView, let snapshot else { return }

            for kind in [UICollectionView.elementKindSectionHeader, UICollectionView.elementKindSectionFooter] {
                for indexPath in collectionView.indexPathsForVisibleSupplementaryElements(ofKind: kind) {
                    guard let section = snapshot.sectionIdentifiers[safe: indexPath.section],
                          let info = kind == UICollectionView.elementKindSectionHeader ? section.header : section.footer,
                          let view = collectionView.supplementaryView(forElementKind: kind, at: indexPath),
                          shownSupplementaryInfos.object(forKey: view) !== info
                    else { continue }
                    configure(view, with: info, section: indexPath.section)
                }
            }
        }

        // MARK: - Kept Items

        internal func markForReconfigure(_ items: [CellInfo]) {
            itemsToReconfigure.formUnion(items)
        }

        /// Returns `target` with the kept items that are shown now and in
        /// `target` marked for reconfiguring, and forgets them.
        private func reconfiguringKeptItems(
            in target: NSDiffableDataSourceSnapshot<SectionInfo, CellInfo>
        ) -> NSDiffableDataSourceSnapshot<SectionInfo, CellInfo> {
            guard !itemsToReconfigure.isEmpty, let applied = dataSource?.snapshot() else { return target }
            let items = itemsToReconfigure.filter {
                target.indexOfItem($0) != nil && applied.indexOfItem($0) != nil
            }
            itemsToReconfigure.removeAll()
            guard !items.isEmpty else { return target }

            var marked = target
            if #available(iOS 15.0, *) {
                marked.reconfigureItems(Array(items))
            } else {
                marked.reloadItems(Array(items))
            }
            return marked
        }

        private func applyViewModel(
            from snapshot: NSDiffableDataSourceSnapshot<SectionInfo, CellInfo>
        ) {
            // Rebuild sections by taking section identifiers and replacing their items
            var rebuiltSections: [SectionInfo] = []
            for section in snapshot.sectionIdentifiers {
                var rebuilt = section
                if !section.isCollapsed {
                    rebuilt.items = snapshot.itemIdentifiers(inSection: section)
                }
                rebuiltSections.append(rebuilt)
            }

            // Use cached pagination flags when reordering; otherwise, fall back to current model
            var newViewModel = presenter?.viewModel ?? SSCollectionViewModel()
            let targetPage = cachedPage ?? newViewModel.page
            let targetHasNext = cachedHasNext ?? newViewModel.hasNext

            // Attempt to restore original page splits using cached section counts per page
            if let splits = cachedPageSectionCounts,
               !splits.isEmpty,
               splits.reduce(0, { $0 + $1.count }) == rebuiltSections.count {
                newViewModel.pageMap.removeAll()
                var cursor = 0
                for entry in splits {
                    let end = cursor + entry.count
                    let slice = Array(rebuiltSections[cursor..<end])
                    newViewModel.setPage(entry.page, sections: slice)
                    cursor = end
                }
                // Restore the current page and hasNext explicitly
                newViewModel.page = targetPage
                newViewModel.hasNext = targetHasNext
            } else {
                // Fallback: store everything into the current page to keep pageMap/sections in sync
                newViewModel.pageMap.removeAll()
                newViewModel.setPage(targetPage, sections: rebuiltSections)
                newViewModel.hasNext = targetHasNext
            }

            // Clear caches after consuming
            cachedPage = nil
            cachedHasNext = nil
            cachedPageSectionCounts = nil

            presenter?.viewModel = newViewModel
        }

        // Build quick lookup for index paths in snapshot
        private func indexPath(
            of item: CellInfo,
            in snapshot: NSDiffableDataSourceSnapshot<SectionInfo, CellInfo>
        ) -> IndexPath? {
            for (sectionIndex, section) in snapshot.sectionIdentifiers.enumerated() {
                let items = snapshot.itemIdentifiers(inSection: section)
                if let row = items.firstIndex(of: item) {
                    return IndexPath(item: row, section: sectionIndex)
                }
            }
            return nil
        }
    }

    // MARK: - PagingConfiguration

    /// Configuration for custom paging behavior in the collection view.
    ///
    /// Use this struct to enable banner-style carousels with paged scrolling,
    /// center alignment, looping, infinite scrolling, and auto-rolling.
    ///
    /// **Requirements:**
    /// - All items must have the same size (computed from the first item).
    /// - Only available for single-section layouts.
    /// - Works best without section headers or footers.
    ///
    /// # Example
    /// ```swift
    /// let config = SSCollectionViewPresenter.PagingConfiguration(
    ///     isAlignCenter: true,
    ///     isAutoRolling: true,
    ///     autoRollingTimeInterval: 4.0
    /// )
    /// collectionView.ss.setPagingEnabled(config)
    /// ```
    public struct PagingConfiguration {
        /// Enables custom paging (replaces `UIScrollView.isPagingEnabled`).
        public var isEnabled: Bool

        /// When `true`, snaps pages to the viewport center after scrolling.
        public var isAlignCenter: Bool

        /// When `true`, wraps around when reaching either end.
        public var isLooping: Bool

        /// Enables infinite scrolling by duplicating content.
        ///
        /// - Important: Only supported with the `.traditional` data source.
        ///   With `.diffable`, an assertion failure is triggered and the
        ///   flag is reset to `false`; use ``isLooping`` instead.
        public var isInfinitePage: Bool

        /// Enables automatic page transitions at regular intervals.
        public var isAutoRolling: Bool

        /// Time interval between automatic page transitions, in seconds.
        public var autoRollingTimeInterval: TimeInterval

        public init(
            isEnabled: Bool = true,
            isAlignCenter: Bool = false,
            isLooping: Bool = false,
            isInfinitePage: Bool = false,
            isAutoRolling: Bool = false,
            autoRollingTimeInterval: TimeInterval = 3.0
        ) {
            self.isEnabled = isEnabled
            self.isAlignCenter = isAlignCenter
            self.isLooping = isLooping
            self.isInfinitePage = isInfinitePage
            self.isAutoRolling = isAutoRolling
            self.autoRollingTimeInterval = autoRollingTimeInterval
        }
    }
}
