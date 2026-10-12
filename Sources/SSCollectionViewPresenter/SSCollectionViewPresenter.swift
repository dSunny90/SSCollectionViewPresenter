//
//  SSCollectionViewPresenter.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2021/04/24.
//

import UIKit

/// Simplifies configuring and managing a `UICollectionView` with a
/// `SSCollectionViewModel`.
///
/// `SSCollectionViewPresenter` bridges your view model with the collection view,
/// automatically handling data source and delegate methods. It provides an
/// easy way to bind cell and supplementary view data with minimal boilerplate.
///
/// - Note: Primarily designed for `UICollectionViewFlowLayout`, though
///         `UICollectionViewCompositionalLayout` is also supported.
@MainActor
public final class SSCollectionViewPresenter: NSObject {
    typealias SectionInfo = SSCollectionViewModel.SectionInfo
    typealias CellInfo = SSCollectionViewModel.CellInfo
    typealias ReusableViewInfo = SSCollectionViewModel.ReusableViewInfo

    // MARK: - Constants

    /// Number of times items are duplicated for infinite scrolling.
    internal let duplicatedItemCount: Int = 3

    // MARK: - Configuration

    /// The layout type used by the collection view.
    internal let layoutKind: LayoutKind

    /// The data source mode (diffable or classic).
    internal let dataSourceMode: DataSourceMode

    // MARK: - ViewModel

    /// The current view model backing the collection view.
    internal var viewModel: SSCollectionViewModel? {
        didSet {
            guard let viewModel, let collectionView else { return }
            // iOS 14 introduced UICollectionView's registration-based API as
            // a more modern alternative to explicit register(_:) calls.
            // I know this API exists, but I have not adopted it here yet
            // because this library still supports iOS 8.
            //
            // Once I raise the library's minimum deployment target to iOS 14 or
            // later, and verify that this approach fits the library well,
            // I plan to revisit the design and consider adopting it.
            for section in viewModel.sections {
                for item in section.items {
                    collectionView.registerCell(item.binderType)
                }
                if let header = section.header {
                    collectionView.registerHeader(header.binderType)
                }
                if let footer = section.footer {
                    collectionView.registerFooter(footer.binderType)
                }
            }
            needsPagingSetup = true
            // Remember the page shown before the change. Laying out the new
            // data may move the offset (and `currentPageIndex` with it)
            // before the paging setup runs. Keep the first value when
            // several changes arrive before one setup.
            if pageIndexToRestore == nil {
                pageIndexToRestore = currentPageIndex
            }

            if #available(iOS 13.0, *) {
                if dataSourceMode == .diffable {
                    diffableSupportCore?.updateSnapshot(with: viewModel)
                }
            }

            if viewModel.isIndexTitlesEnabled {
                let map = viewModel.buildIndexTitleMap()
                cachedIndexTitles = map.titles
                cachedIndexTitlePaths = map.indexPaths
            } else {
                cachedIndexTitles.removeAll()
                cachedIndexTitlePaths.removeAll()
            }
        }
    }

    // MARK: - Action Handling

    /// The action handler responsible for dispatching actions.
    internal var actionHandler: AnyActionHandlingProvider?

    // MARK: - Primary Action (iOS 16+)

    /// Asked on each primary-action tap. Returns a non-nil closure to run
    /// when the action should proceed, or `nil` to veto the action for that
    /// cell. `nil` (no block set) vetoes by default.
    internal var performPrimaryActionBlock: ((IndexPath, CellInfo) -> (() -> Void)?)?

    // MARK: - Pagination

    /// Closure called when the next page of data should be loaded.
    internal var nextRequestBlock: ((SSCollectionViewModel) -> Void)? {
        didSet { requestFirstPageIfNeeded() }
    }

    /// Flag indicating whether a pagination request is in progress.
    ///
    /// Set when `nextRequestBlock` is called. Cleared only when the response
    /// arrives through ``updateViewModel(_:)`` (every `ss` view model API)
    /// or by ``finishNextRequest()``. Internal write-backs to `viewModel`
    /// (selection, collapse, reorder) do not clear it.
    internal var isLoadingNextPage: Bool = false

    // MARK: - Scroll Delegate

    /// Proxy for forwarding scroll view delegate methods.
    internal weak var scrollViewDelegateProxy: UIScrollViewDelegate?

    // MARK: - Prefetching

    /// Closure called when items should be prefetched.
    internal var prefetchBlock: (([CellInfo]) -> Void)?

    /// Closure called when prefetching should be cancelled.
    internal var cancelPrefetchBlock: (([CellInfo]) -> Void)?

    // MARK: - Index Title Cache

    /// Cached index title map, rebuilt whenever the view model changes.
    internal var cachedIndexTitles: [String] = []
    internal var cachedIndexTitlePaths: [IndexPath] = []

    // MARK: - Diffable Data Source Support

    @available(iOS 13.0, *)
    private var diffableSupportCore: DiffableSupportCore? {
        get {
            _diffableSupportCore as? DiffableSupportCore
        }
        set {
            _diffableSupportCore = newValue
        }
    }

    private var _diffableSupportCore: Any?

    // MARK: - Paging Options

    /// The paging configuration for the collection view.
    ///
    /// The single source of truth for auto-rolling: turning
    /// `isAutoRolling` on schedules the first tick, turning it off cancels
    /// any pending tick, and changing the interval reschedules. The interval
    /// is normalized on every assignment (see
    /// ``normalizedAutoRollingTimeInterval(_:)``).
    internal var pagingConfig = PagingConfiguration(isEnabled: false) {
        didSet {
            pagingConfig.autoRollingTimeInterval = Self.normalizedAutoRollingTimeInterval(
                pagingConfig.autoRollingTimeInterval
            )
            if pagingConfig.isInfinitePage,
               !Self.supportsInfinitePage(dataSourceMode: dataSourceMode) {
                assertionFailure(
                    "⚠️ [SSCollectionViewPresenter] isInfinitePage is not supported with the diffable data source. Use isLooping instead."
                )
                pagingConfig.isInfinitePage = false
            }
            guard pagingConfig.isAutoRolling != oldValue.isAutoRolling
                  || pagingConfig.autoRollingTimeInterval != oldValue.autoRollingTimeInterval
            else { return }

            if pagingConfig.isAutoRolling {
                scheduleAutoRolling()
            } else {
                cancelAutoRolling()
            }
        }
    }

    /// Whether infinite paging can be used with the given data source mode.
    ///
    /// Infinite paging lays every item out three times. The traditional data
    /// source maps the extra index paths back to the same items, but a
    /// diffable snapshot needs every item to be unique, so it cannot hold
    /// the copies.
    internal static func supportsInfinitePage(dataSourceMode: DataSourceMode) -> Bool {
        dataSourceMode == .traditional
    }

    internal var isCustomPagingEnabled: Bool {
        get { pagingConfig.isEnabled }
        set { pagingConfig.isEnabled = newValue }
    }

    internal var isAlignCenter: Bool { pagingConfig.isAlignCenter }

    internal var isLooping: Bool { pagingConfig.isLooping }

    internal var isInfinitePage: Bool { pagingConfig.isInfinitePage }

    internal var isAutoRolling: Bool {
        get { pagingConfig.isAutoRolling }
        set { pagingConfig.isAutoRolling = newValue }
    }

    internal var pagingTimeInterval: TimeInterval {
        get { pagingConfig.autoRollingTimeInterval }
        set { pagingConfig.autoRollingTimeInterval = newValue }
    }

    // MARK: - Auto-Rolling State

    /// Fallback interval used when an invalid auto-rolling interval is given.
    internal static let defaultAutoRollingTimeInterval: TimeInterval = 3.0

    /// Shortest allowed auto-rolling interval. Keeps the interval longer
    /// than the page scroll animation (about 0.3 seconds).
    internal static let minimumAutoRollingTimeInterval: TimeInterval = 0.5

    /// Whether an auto-rolling tick is currently scheduled.
    internal private(set) var hasPendingAutoRollingTick: Bool = false

    /// Hidden subview that reports when the collection view is resized, or
    /// enters or leaves a window. Installed for flow layouts and when
    /// auto-rolling is turned on, at most once per collection view.
    private weak var observerView: CollectionViewObserverView?

    // MARK: - Reorder

    /// Whether drag & drop reordering is enabled.
    internal var isReorderEnabled: Bool = false

    /// Determines if a specific item can be dragged. Defaults to `true` if nil.
    internal var canDragItemBlock: ((CellInfo) -> Bool)? {
        didSet {
            if isReorderEnabled, #available(iOS 14.0, *), dataSourceMode == .diffable {
                configureDragDrop()
            }
        }
    }

    /// Called with the items about to move, before the snapshot is applied.
    internal var willReorderBlock: (([(indexPath: IndexPath, cellInfo: CellInfo)]) -> Void)? {
        didSet {
            if isReorderEnabled, #available(iOS 14.0, *), dataSourceMode == .diffable {
                configureDragDrop()
            }
        }
    }

    /// Called after the snapshot is applied with moved items and destination.
    internal var didReorderBlock: (([(indexPath: IndexPath, cellInfo: CellInfo)], IndexPath) -> Void)? {
        didSet {
            if isReorderEnabled, #available(iOS 14.0, *), dataSourceMode == .diffable {
                configureDragDrop()
            }
        }
    }

    /// Provides custom `UIDragPreviewParameters` for a dragged item.
    internal var dragPreviewParametersBlock: ((IndexPath) -> UIDragPreviewParameters?)?

    /// Provides a custom preview view for a dragged item. Returns nil for default.
    internal var dragPreviewProviderBlock: ((CellInfo) -> UIView?)?

    // MARK: - External Drag & Drop Handlers (iPad)

    /// Whether external drag & drop is enabled.
    ///
    /// When enabled, items can be dragged out to or dropped in from
    /// other apps on iPad.
    internal var isExternalDragDropEnabled: Bool = false

    /// Optional provider to build an NSItemProvider
    /// for a given cell & cell info when a drag begins.
    internal var dragItemProviderBlock: ((UICollectionViewCell, CellInfo) -> NSItemProvider?)?

    /// UTType identifiers accepted for external drops.
    /// Only drop sessions advertising a matching type are forwarded to
    /// `externalDropHandler`.
    internal var acceptedExternalDropTypeIdentifiers: [String] = []

    /// Converts an externally dropped value into a `CellInfo` at the
    /// destination index path. Return `nil` to reject the drop.
    internal var externalDropHandler: ((Any?, IndexPath) -> CellInfo?)?

    // MARK: - Page Event Callbacks

    /// Called just before a page becomes visible.
    internal var pageWillAppearBlock: ((UICollectionView, Int) -> Void)?

    /// Called right after a page becomes visible
    internal var pageDidAppearBlock: ((UICollectionView, Int) -> Void)?

    /// Called just before a page disappears from view.
    internal var pageWillDisappearBlock: ((UICollectionView, Int) -> Void)?

    /// Called immediately after a page disappears from view.
    internal var pageDidDisappearBlock: ((UICollectionView, Int) -> Void)?

    // MARK: - Compositional Layout Callbacks

    /// Per-section `visibleItemsInvalidationHandler` closures, keyed by
    /// section index. A negative key (`-1`) is reserved for an
    /// "all sections" handler used when no per-section handler is set.
    ///
    /// Stored as `Any` to avoid `@available` annotations on stored properties;
    /// the actual type is ``VisibleItemsInvalidationHandler`` (iOS 13+).
    internal var visibleItemsInvalidationHandlers: [Int: Any] = [:]

    // MARK: - Collection View Reference

    /// The collection view being managed by this presenter.
    private(set) weak var collectionView: UICollectionView?

    // MARK: - Paging State

    /// The zero-based index of the current page.
    internal var currentPageIndex: Int = 0

    /// Indicates whether a programmatic scroll animation is in progress.
    internal var isProgrammaticScrollAnimating: Bool = false {
        didSet {
            guard isProgrammaticScrollAnimating != oldValue else { return }
            programmaticScrollStartTime = isProgrammaticScrollAnimating ? CACurrentMediaTime() : nil
        }
    }

    /// When the current programmatic scroll started, used to detect a scroll
    /// whose end callback never arrived.
    internal var programmaticScrollStartTime: CFTimeInterval?

    /// A programmatic scroll still marked as animating after this many
    /// seconds is treated as lost. UIKit's page scroll animation takes about
    /// 0.3 seconds.
    internal static let programmaticScrollStaleTimeout: CFTimeInterval = 1.0

    /// Accumulated page offset requested during an ongoing animation.
    internal var pendingPageOffset: Int = 0

    /// Returns `true` if any paging mode is active.
    internal var isPagingEnabled: Bool {
        isCustomPagingEnabled || isInfinitePage || isAutoRolling
    }

    /// Set whenever `viewModel` changes; cleared by
    /// ``performPagingSetupIfNeeded()`` once the paging state has been
    /// brought in line with the new data.
    internal var needsPagingSetup: Bool = false

    /// Item count of the paging section at the last paging setup.
    private var lastPagingItemCount: Int = 0

    /// Page shown when `viewModel` last changed, kept until the paging
    /// setup moves back to it.
    private var pageIndexToRestore: Int?

    /// Page shown when the collection view was resized, kept until the new
    /// sizes are laid out.
    private var pageIndexBeforeResize: Int?

    /// Adjusted content inset across the scroll direction at its last
    /// change.
    private var lastCrossAxisInset: CGFloat = 0

    /// Set when the inset across the scroll direction changed. The items are
    /// laid out again after the current layout pass.
    private var needsRelayoutForInset: Bool = false

    /// Safe area at the last adjusted content inset change.
    private var lastSafeAreaInsets: UIEdgeInsets = .zero

    /// Set when the safe area changed during a scroll. The page is aligned
    /// once the scroll ends.
    private var needsPageAlignment: Bool = false

    /// Set while a page move is on its way and `pageDidAppear` has not been
    /// reported yet. A resize or a data change can stop the move for good.
    internal var isPageAppearancePending: Bool = false

    /// True while the offset moves back to a page after a data change, a
    /// resize or a safe area change. Scroll callbacks caused by that move
    /// are not page changes and are ignored.
    internal private(set) var isRestoringPage: Bool = false

    // MARK: - Initialization

    public init(
        collectionView: UICollectionView,
        layoutKind: LayoutKind,
        actionHandler: (any ActionHandlingProvider)? = nil,
        dataSourceMode: DataSourceMode = .traditional
    ) {
        self.collectionView = collectionView
        self.layoutKind = layoutKind
        if let actionHandler = actionHandler {
            self.actionHandler = AnyActionHandlingProvider(actionHandler)
        }
        self.dataSourceMode = dataSourceMode
        super.init()
        configureLayout()
        configureDataSource()
        collectionView.delegate = self
        collectionView.prefetchDataSource = self
        collectionView.registerDefaultCell()
        collectionView.registerDefaultReusableViews(
            ofKind: UICollectionView.elementKindSectionHeader
        )
        collectionView.registerDefaultReusableViews(
            ofKind: UICollectionView.elementKindSectionFooter
        )
        if case .flow = layoutKind {
            installObserverViewIfNeeded()
        }
    }

    // MARK: - ViewModel Replacement

    /// Replaces the view model and fires page lifecycle callbacks.
    ///
    /// Unlike a plain `viewModel` assignment (which only registers types),
    /// this method additionally notifies `pageWillAppear` / `pageDidAppear`
    /// when paging is active.
    ///
    /// Use this for **full replacements** (`setViewModel`, `buildViewModel`,
    /// `extendViewModel`). For incremental mutations (append, insert, delete,
    /// update), assign to `viewModel` directly.
    ///
    /// Every `ss` view model API ends here, so this is also where a pending
    /// next-page request is considered answered.
    internal func updateViewModel(_ viewModel: SSCollectionViewModel) {
        isLoadingNextPage = false
        defer { requestFirstPageIfNeeded() }

        var viewModel = viewModel
        if #available(iOS 13.0, *), dataSourceMode == .diffable, let current = self.viewModel {
            keepShownInstances(in: &viewModel, from: current)
        }

        guard let collectionView else {
            self.viewModel = viewModel
            return
        }
        // A page that no longer exists falls back to the first page, so the
        // callbacks below never report an index outside the new data.
        if currentPageIndex >= viewModel.sections.first?.items.count ?? 0 {
            currentPageIndex = 0
        }
        if isPagingEnabled {
            pageWillAppearBlock?(collectionView, currentPageIndex)
        }
        self.viewModel = viewModel
        reportPageDidAppear()
    }

    /// Swaps items and sections that have the same identifier as shown
    /// ones for the shown instances, so a diffable data source treats them
    /// as unchanged and animates only real insertions, removals and moves.
    ///
    /// A kept item takes the new state, action closure and index title, and
    /// is reconfigured on the next apply. Each shown instance is used once.
    /// A section whose header or footer view type changed is not kept.
    @available(iOS 13.0, *)
    private func keepShownInstances(in viewModel: inout SSCollectionViewModel,
                                    from current: SSCollectionViewModel) {
        var shownItems: [String: CellInfo] = [:]
        var shownSections: [String: SectionInfo] = [:]
        for section in current.sections {
            if let id = section.identifier { shownSections[id] = section }
            for item in section.items {
                if let id = item.identifier { shownItems[id] = item }
            }
        }
        guard !shownItems.isEmpty || !shownSections.isEmpty else { return }

        var changed: [CellInfo] = []
        for s in viewModel.sections.indices {
            if let id = viewModel.sections[s].identifier,
               let shown = shownSections.removeValue(forKey: id),
               shown.header?.binderType == viewModel.sections[s].header?.binderType,
               shown.footer?.binderType == viewModel.sections[s].footer?.binderType {
                viewModel.sections[s].takeIdentity(of: shown)
            }
            for i in viewModel.sections[s].items.indices {
                let item = viewModel.sections[s].items[i]
                guard let id = item.identifier,
                      let shown = shownItems.removeValue(forKey: id),
                      shown !== item,
                      shown.binderType == item.binderType
                else { continue }
                shown.state = item.state
                shown.actionClosure = item.actionClosure
                shown.indexTitle = item.indexTitle
                viewModel.sections[s].items[i] = shown
                changed.append(shown)
            }
        }
        diffableSupportCore?.markForReconfigure(changed)
    }

    // MARK: - Paging Setup

    /// Brings the paging state in line with the current data, once per
    /// `viewModel` change.
    ///
    /// Called after the collection view has laid out the new data: from
    /// `numberOfSections(in:)` (deferred to the next run loop turn) in
    /// traditional mode, and from the snapshot apply completion in diffable
    /// mode. Repeated layout passes without a data change do nothing.
    ///
    /// - Item count changed: the same offset would now show a different
    ///   item, so the offset is moved back to the page shown before the
    ///   change. The first load (the section was empty before) and a page
    ///   that no longer exists go to the first page. With the same item
    ///   count the offset is left as it is.
    /// - Infinite paging: re-centers the offset in the middle copy.
    /// - Auto-rolling: starts it if no tick is pending; a pending tick is
    ///   left alone so frequent updates do not keep postponing it.
    internal func performPagingSetupIfNeeded() {
        guard let collectionView, needsPagingSetup else { return }
        needsPagingSetup = false
        let restoringPage = pageIndexToRestore ?? currentPageIndex
        pageIndexToRestore = nil
        collectionView.layoutIfNeeded()

        let itemCount = viewModel?.sections.first?.items.count ?? 0
        let previousItemCount = lastPagingItemCount
        lastPagingItemCount = itemCount

        if isPagingEnabled, itemCount > 0, itemCount != previousItemCount {
            let page = (previousItemCount > 0 && restoringPage < itemCount) ? restoringPage : 0
            currentPageIndex = page
            pendingPageOffset = 0
            // Setting the offset stops any running scroll animation, and
            // UIKit reports that as ended at the stopped offset. Ignore it.
            isRestoringPage = true
            collectionView.setContentOffset(toPage: page, itemCount: itemCount)
            isRestoringPage = false
            finishStoppedPageMove()
        }
        if isInfinitePage {
            collectionView.remapContentOffsetIfNeeded()
        }
        if isAutoRolling, !hasPendingAutoRollingTick {
            scheduleAutoRolling()
        }
    }

    // MARK: - Next Page Request

    /// Requests the first page when the view model has no sections yet but
    /// reports `hasNext`.
    ///
    /// Runs on the next run loop turn so that a handler registered right
    /// after the view model is set still receives the call.
    private func requestFirstPageIfNeeded() {
        guard let viewModel = viewModel,
              viewModel.sections.isEmpty,
              viewModel.hasNext,
              !isLoadingNextPage,
              nextRequestBlock != nil
        else { return }

        isLoadingNextPage = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            guard let viewModel = self.viewModel,
                  let nextRequestBlock = self.nextRequestBlock
            else {
                self.isLoadingNextPage = false
                return
            }
            nextRequestBlock(viewModel)
        }
    }

    /// Marks the pending next-page request as finished without new data,
    /// for example after it failed, so that it can be requested again.
    internal func finishNextRequest() {
        isLoadingNextPage = false
    }

    // MARK: - Section/Item Control

    /// Updates the state of a visible cell without reloading it.
    ///
    /// Applies `newState` directly to the bound cell if it is currently visible.
    /// Has no effect if the cell is not visible or if `newState` does not match
    /// the existing state type.
    ///
    /// - Parameters:
    ///   - newState: The new state to apply to the cell.
    ///   - indexPath: The index path of the cell to update.
    internal func reconfigureItem<T>(_ newState: T, at indexPath: IndexPath) {
        guard let collectionView = collectionView,
              let item = viewModel?[safe: indexPath.section]?[safe: indexPath.item],
              item.state is T else { return }

        if let cell = collectionView.cellForItem(at: indexPath) {
            item.state = newState
            item.apply(to: cell)
        }
    }

    /// Updates the state of a visible section header without reloading it.
    ///
    /// Applies `newState` directly to the bound supplementary view if it is
    /// currently visible. Has no effect if the header is not visible or if
    /// `newState` does not match the existing state type.
    ///
    /// - Parameters:
    ///   - newState: The new state to apply to the header view.
    ///   - section: The index of the section whose header to update.
    internal func reconfigureHeader<T>(_ newState: T, at section: Int) {
        guard let collectionView = collectionView,
              let header = viewModel?[safe: section]?.header,
              header.state is T else { return }

        if let view = collectionView.supplementaryView(
            forElementKind: UICollectionView.elementKindSectionHeader,
            at: IndexPath(item: 0, section: section)
        ) {
            header.state = newState
            header.apply(to: view)
        }
    }

    /// Updates the state of a visible section footer without reloading it.
    ///
    /// Applies `newState` directly to the bound supplementary view if it is
    /// currently visible. Has no effect if the footer is not visible or if
    /// `newState` does not match the existing state type.
    ///
    /// - Parameters:
    ///   - newState: The new state to apply to the footer view.
    ///   - section: The index of the section whose footer to update.
    internal func reconfigureFooter<T>(_ newState: T, at section: Int) {
        guard let collectionView = collectionView,
              let footer = viewModel?[safe: section]?.footer,
              footer.state is T else { return }

        if let view = collectionView.supplementaryView(
            forElementKind: UICollectionView.elementKindSectionFooter,
            at: IndexPath(item: 0, section: section)
        ) {
            footer.state = newState
            footer.apply(to: view)
        }
    }

    /// Clears the selection tracking state.
    ///
    /// This only clears the presenter's internal tracking set.
    /// To also visually deselect cells, iterate
    /// `UICollectionView.indexPathsForSelectedItems` and call
    /// `deselectItem(at:animated:)` on the collection view.
    internal func clearSelectedItems() {
        guard let collectionView = collectionView,
              let viewModel = viewModel else { return }

        // Capture UI-selected index paths before we clear them
        let indexPaths = Set(collectionView.indexPathsForSelectedItems ?? [])

        // 1) Visually deselect items so UICollectionView updates its state
        //    and the delegate's didDeselect is fired for visible cells
        for indexPath in indexPaths {
            collectionView.deselectItem(at: indexPath, animated: false)
        }

        // 2) Ensure model's selection state is cleared for any items that
        //    remain selected only in the model (e.g., offscreen cells)
        for (section, sectionInfo) in viewModel.sections.enumerated() {
            for (item, cellInfo) in sectionInfo.items.enumerated()
            where cellInfo.isSelected
            {
                let indexPath = IndexPath(item: item, section: section)
                if let cell = collectionView.cellForItem(at: indexPath) {
                    // Forward didDeselect to the binder and clear selection flag
                    cellInfo.didDeselect(to: cell)
                } else {
                    // If the cell is not visible, just clear the selection state
                    cellInfo.isSelected = false
                }
            }
        }

        // Write back the model for consistency
        self.viewModel = viewModel
    }

    /// Toggles the collapsed state of the specified section and animates
    /// the changes.
    ///
    /// Updates `isCollapsed` on the section model first, then animates the
    /// change: with `performBatchUpdates` for the traditional data source,
    /// and by applying the snapshot (which leaves out the items of collapsed
    /// sections) for the diffable data source.
    ///
    /// - Parameters:
    ///   - section: The index of the section to toggle.
    ///   - completion: A closure called after the animation completes.
    ///                 Receives `true` if the section is now collapsed,
    ///                 `false` if expanded.
    internal func toggleSection(_ section: Int, completion: @escaping ((Bool) -> Void)) {
        guard let collectionView = collectionView,
              var model = viewModel else { return }

        let wasCollapsed = model[section].isCollapsed
        let indexPaths = (0..<model[section].count).map {
            IndexPath(item: $0, section: section)
        }

        model[section].isCollapsed = !wasCollapsed
        self.viewModel = model

        // A diffable data source must be changed through snapshots only:
        // the new view model already left the collapsed items out of it.
        if #available(iOS 13.0, *), dataSourceMode == .diffable {
            diffableSupportCore?.applySnapshot(animated: true) {
                completion(!wasCollapsed)
            }
            return
        }

        collectionView.performBatchUpdates {
            if wasCollapsed {
                collectionView.insertItems(at: indexPaths)
            } else {
                collectionView.deleteItems(at: indexPaths)
            }
        } completion: { _ in
            completion(!wasCollapsed)
        }
    }

    // MARK: - Configuration

    /// Configures the collection view's layout based on the specified layout kind.
    ///
    /// Sets up either a `UICollectionViewFlowLayout` or
    /// `UICollectionViewCompositionalLayout` depending on the configuration.
    private func configureLayout() {
        guard let collectionView = collectionView else { return }
        switch layoutKind {
        case .flow:
            if collectionView.collectionViewLayout as? UICollectionViewFlowLayout == nil {
                let layout = UICollectionViewFlowLayout()
                collectionView.setCollectionViewLayout(layout, animated: false)
            }
        case .compositional(let config):
            if #available(iOS 13.0, *) {
                if let config = config, collectionView.collectionViewLayout as? UICollectionViewCompositionalLayout == nil {
                    let layout = config.makeLayout(
                        viewModelProvider: { [weak self] in
                            guard let self = self else { return nil }
                            return self.viewModel
                        },
                        visibleItemsInvalidationHandlerProvider: { [weak self] sectionIndex in
                            guard let self = self else { return nil }
                            let handler = self.visibleItemsInvalidationHandlers[sectionIndex]
                                ?? self.visibleItemsInvalidationHandlers[-1]
                            return handler as? VisibleItemsInvalidationHandler
                        }
                    )
                    collectionView.setCollectionViewLayout(layout, animated: false)
                }
            } else {
                assertionFailure("Compositional is not supported below iOS 13.")
            }
        case .list(let config):
            if #available(iOS 14.0, *) {
                if let config = config, collectionView.collectionViewLayout as? UICollectionViewCompositionalLayout == nil {
                    let layout = config.makeLayout()
                    collectionView.setCollectionViewLayout(layout, animated: false)
                }
            } else {
                assertionFailure("List layout is not supported below iOS 14.")
            }
        }
    }

    /// Configures the data source for the collection view.
    ///
    /// Sets up either traditional data source callbacks or a diffable data source
    /// based on the specified mode.
    private func configureDataSource() {
        guard let collectionView = collectionView else { return }
        switch dataSourceMode {
        case .traditional:
            collectionView.dataSource = self
        case .diffable:
            if #available(iOS 13.0, *) {
                self.diffableSupportCore = DiffableSupportCore()
                self.diffableSupportCore?.presenter = self
                self.diffableSupportCore?.configureDiffableDataSource(
                    in: collectionView,
                    anyActionHandler: actionHandler
                )
            } else {
                assertionFailure("Diffable is not supported below iOS 13.")
            }
        }
    }

    // MARK: - Drag&Drop Configuration

    /// Configures drag & drop on the collection view.
    ///
    /// When either `isReorderEnabled` or `isExternalDragDropEnabled` is
    /// `true`, sets `dragInteractionEnabled = true` and assigns the
    /// presenter as both `dragDelegate` and `dropDelegate`.
    ///
    /// If `isReorderEnabled` is `true` and the data source is `.diffable`,
    /// reordering handlers are also applied via
    /// `DiffableSupportCore.configureReorderingHandlers(canDragItem:willReorder:didReorder:)`.
    ///
    /// - Note: Both reordering and external drag & drop are incompatible
    ///   with infinite paging. If either is enabled alongside
    ///   `isInfinitePage`, an assertion failure is triggered and both
    ///   flags are reset to `false`.
    internal func configureDragDrop() {
        guard let collectionView = collectionView else { return }
        if isReorderEnabled || isExternalDragDropEnabled {
            guard !isInfinitePage else {
                assertionFailure(
                    "⚠️ [SSCollectionViewPresenter] Reorder / External Drag&Drop is not supported with infinite paging."
                )
                isReorderEnabled = false
                isExternalDragDropEnabled = false
                return
            }
            collectionView.dragInteractionEnabled = true
            collectionView.dragDelegate = self
            collectionView.dropDelegate = self

            if isReorderEnabled, #available(iOS 14.0, *), dataSourceMode == .diffable {
                diffableSupportCore?.configureReorderingHandlers(
                    canDragItem: canDragItemBlock,
                    willReorder: willReorderBlock,
                    didReorder: didReorderBlock
                )
            }
        } else {
            collectionView.dragInteractionEnabled = false
            collectionView.dragDelegate = nil
            collectionView.dropDelegate = nil
        }
    }

    // MARK: - Index Resolution

    /// Resolves a collection view index path to its backing `CellInfo`.
    ///
    /// When infinite paging is active the collection view shows the section's
    /// items several times, so the displayed item index is wrapped back into
    /// the model's range. Otherwise the index is used as is.
    ///
    /// Use the returned `modelIndexPath` only for model lookups. To find the
    /// on-screen cell, keep using the original (displayed) index path.
    ///
    /// - Parameter indexPath: The index path as reported by the collection view.
    /// - Returns: The cell info and its index path in the view model, or `nil`
    ///   if the section is missing, empty, or the index is out of range.
    internal func resolveCellInfo(
        at indexPath: IndexPath
    ) -> (cellInfo: CellInfo, modelIndexPath: IndexPath)? {
        guard let items = viewModel?[safe: indexPath.section]?.items,
              !items.isEmpty else { return nil }

        let modelIndex = isInfinitePage ? indexPath.item % items.count : indexPath.item
        guard let cellInfo = items[safe: modelIndex] else { return nil }

        return (cellInfo, IndexPath(item: modelIndex, section: indexPath.section))
    }

    // MARK: - Pagination

    /// Determines whether the next page should be loaded based on scroll position.
    ///
    /// Checks if the user has scrolled close enough to the end and whether
    /// pagination is available and not already in progress.
    ///
    /// - Returns: `true` if the next page should be requested; otherwise, `false`.
    internal func shouldLoadNextPage() -> Bool {
        guard let collectionView = collectionView, let viewModel = viewModel,
              viewModel.hasNext, isLoadingNextPage == false
        else { return false }

        return (collectionView.currentOffset > collectionView.contentLength - collectionView.boundsLength * 3)
    }

    // MARK: - Auto-Rolling

    /// Whether auto-rolling can advance a page right now.
    internal enum AutoRollingAvailability: Equatable {
        /// A tick may scroll to the next page.
        case available
        /// Temporarily blocked (the user is touching or scrolling, another
        /// programmatic scroll is animating, or the view is covered by a
        /// presented view controller). Try again after one interval.
        case deferred
        /// Blocked until something changes (auto-rolling is off, the view
        /// left the window, there are fewer than two items, or another
        /// presenter has replaced this one on the collection view).
        /// Restarted by the event that clears it.
        case unavailable
    }

    /// Evaluates the conditions for auto-rolling.
    internal var autoRollingAvailability: AutoRollingAvailability {
        guard isAutoRolling,
              let collectionView,
              collectionView.presenter === self,
              collectionView.window != nil,
              (viewModel?.sections.first?.items.count ?? 0) > 1
        else { return .unavailable }

        if collectionView.isTracking
            || collectionView.isDragging
            || collectionView.isDecelerating
            || isProgrammaticScrollAnimating
            || owningViewController?.presentedViewController != nil
        {
            return .deferred
        }
        return .available
    }

    /// Returns a usable auto-rolling interval.
    ///
    /// Non-finite or non-positive values are rejected (assertion in debug)
    /// and replaced by ``defaultAutoRollingTimeInterval``; values below
    /// ``minimumAutoRollingTimeInterval`` are raised to it.
    internal static func normalizedAutoRollingTimeInterval(
        _ interval: TimeInterval
    ) -> TimeInterval {
        guard interval.isFinite, interval > 0 else {
            assertionFailure(
                "⚠️ [SSCollectionViewPresenter] autoRollingTimeInterval must be a positive number (got \(interval)). Using \(defaultAutoRollingTimeInterval)."
            )
            return defaultAutoRollingTimeInterval
        }
        return max(interval, minimumAutoRollingTimeInterval)
    }

    /// Schedules the next auto-rolling tick after `pagingTimeInterval`,
    /// replacing any pending one.
    ///
    /// This is the only place that schedules a tick. Nothing is scheduled
    /// while auto-rolling is ``AutoRollingAvailability/unavailable``.
    internal func scheduleAutoRolling() {
        cancelAutoRolling()
        guard isAutoRolling else { return }
        installObserverViewIfNeeded()
        guard autoRollingAvailability != .unavailable else { return }

        hasPendingAutoRollingTick = true
        perform(
            #selector(self.autoRollingTick),
            with: nil,
            afterDelay: pagingTimeInterval
        )
    }

    /// Cancels the pending auto-rolling tick, if any.
    ///
    /// Does not change `isAutoRolling`.
    internal func cancelAutoRolling() {
        hasPendingAutoRollingTick = false
        NSObject.cancelPreviousPerformRequests(
            withTarget: self,
            selector: #selector(self.autoRollingTick),
            object: nil
        )
    }

    /// Advances one page if auto-rolling is available.
    ///
    /// The scroll goes through the same programmatic-scroll state as
    /// ``moveToNextPage(animated:)``, so page moves requested during the
    /// animation are queued. The next tick is rescheduled when the animation
    /// ends (`scrollViewDidEndScrollingAnimation(_:)`); a fallback tick is
    /// scheduled in case that callback never arrives.
    @objc internal func autoRollingTick() {
        hasPendingAutoRollingTick = false
        endStaleProgrammaticScrollIfNeeded()

        switch autoRollingAvailability {
        case .unavailable:
            return
        case .deferred:
            scheduleAutoRolling()
        case .available:
            guard let collectionView else { return }
            isProgrammaticScrollAnimating = true
            collectionView.scrollPages(by: 1, animated: true)
            // Fallback in case the animation's end callback never arrives.
            // Normally `scrollViewDidEndScrollingAnimation(_:)` replaces it,
            // so the interval is measured from the end of the animation.
            scheduleAutoRolling()
        }
    }

    /// Clears a programmatic scroll state whose end callback never arrived,
    /// so that auto-rolling and queued page moves are not blocked forever.
    private func endStaleProgrammaticScrollIfNeeded() {
        guard isProgrammaticScrollAnimating,
              let startTime = programmaticScrollStartTime,
              CACurrentMediaTime() - startTime > Self.programmaticScrollStaleTimeout
        else { return }
        endProgrammaticScrollAnimating()
        pendingPageOffset = 0
    }

    /// The nearest view controller in the collection view's responder chain.
    private var owningViewController: UIViewController? {
        var responder: UIResponder? = collectionView
        while let current = responder {
            if let viewController = current as? UIViewController {
                return viewController
            }
            responder = current.next
        }
        return nil
    }

    /// Adds the hidden observer view to the collection view.
    ///
    /// There is at most one observer per collection view: a presenter set up
    /// again on the same collection view (`setupPresenter`) reuses the one
    /// already there. The observer reports to whichever presenter the
    /// collection view currently has, so it never needs rebinding.
    private func installObserverViewIfNeeded() {
        guard observerView == nil, let collectionView else { return }

        if let existing = collectionView.subviews.lazy
            .compactMap({ $0 as? CollectionViewObserverView })
            .first
        {
            observerView = existing
            return
        }

        let observer = CollectionViewObserverView(
            frame: CGRect(origin: .zero, size: collectionView.bounds.size)
        )
        observerView = observer
        collectionView.addSubview(observer)
        // Turn reporting on only after adding: `addSubview` calls
        // `didMoveToWindow()` synchronously, which would otherwise re-enter
        // `scheduleAutoRolling()` while it is still running.
        observer.isReporting = true
    }

    /// Called by the observer view when the collection view enters or
    /// leaves a window.
    internal func collectionViewDidMoveToWindow(_ window: UIWindow?) {
        if window == nil {
            cancelAutoRolling()
        } else {
            scheduleAutoRolling()
        }
    }

    // MARK: - Resize

    /// Called by the observer view when the collection view's size changes,
    /// such as on rotation or when a foldable device opens.
    ///
    /// A flow layout does not ask for item sizes again on its own, so cells
    /// sized from the collection view would keep their old size. A vertical
    /// list without paging skips height-only changes: they are frequent
    /// (keyboard, sheets) and rarely affect its items.
    ///
    /// UIKit adjusts the offset right after this call, so the current page is
    /// remembered here and restored by ``collectionViewDidLayout()``.
    internal func collectionViewDidResize(from oldSize: CGSize, to newSize: CGSize) {
        guard let collectionView,
              let flowLayout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout,
              oldSize.width != newSize.width
                || flowLayout.scrollDirection == .horizontal
                || isPagingEnabled
                || collectionView.isPagingEnabled
        else { return }

        flowLayout.invalidateLayout()

        // Before the first paging setup there is no page to keep.
        if isPagingEnabled, lastPagingItemCount > 0, pageIndexBeforeResize == nil {
            pageIndexBeforeResize = currentPageIndex
            isRestoringPage = true
        }
    }

    /// Called by the observer view after the collection view has laid out
    /// its items.
    internal func collectionViewDidLayout() {
        if needsRelayoutForInset {
            needsRelayoutForInset = false
            collectionView?.collectionViewLayout.invalidateLayout()
        }
        restorePageAfterResizeIfNeeded()
    }

    /// Lays out the items again when the inset across the scroll direction
    /// changes.
    ///
    /// When a vertical list gets narrower, its old content is wider than the
    /// new bounds for a moment. UIKit then counts the side safe area as an
    /// inset and lays out the items in the space left. It drops the inset
    /// afterwards, but a flow layout keeps the items where they are.
    private func setNeedsRelayoutIfCrossAxisInsetChanged() {
        guard let collectionView,
              let flowLayout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout
        else { return }
        let inset = collectionView.adjustedContentInset
        let crossAxisInset = flowLayout.scrollDirection == .vertical
            ? inset.left + inset.right
            : inset.top + inset.bottom
        guard crossAxisInset != lastCrossAxisInset else { return }
        lastCrossAxisInset = crossAxisInset
        // Invalidating during a layout pass does not move visible cells.
        needsRelayoutForInset = true
        observerView?.setNeedsLayout()
    }

    /// Moves back to the page shown before a resize.
    ///
    /// Auto-rolling starts its interval over, so while the size keeps
    /// changing (dragging a Split View divider) no page move begins only to
    /// be stopped by the next change.
    private func restorePageAfterResizeIfNeeded() {
        guard let page = pageIndexBeforeResize else { return }
        pageIndexBeforeResize = nil
        restorePage(page)
        if isAutoRolling {
            scheduleAutoRolling()
        }
        finishStoppedPageMove()
    }

    /// Keeps the current page in place when the safe area changes.
    ///
    /// UIKit moves the offset by the change in the adjusted content inset,
    /// even if the size stays the same: turning a device from one landscape
    /// side to the other, or hiding a navigation bar. Page positions do not
    /// depend on the safe area, so the page would stay off by that amount.
    ///
    /// Other inset changes, such as a refresh control, are left alone.
    internal func adjustedContentInsetDidChange() {
        setNeedsRelayoutIfCrossAxisInsetChanged()

        guard let collectionView,
              collectionView.safeAreaInsets != lastSafeAreaInsets
        else { return }
        lastSafeAreaInsets = collectionView.safeAreaInsets

        guard isPagingEnabled, lastPagingItemCount > 0,
              collectionView.collectionViewLayout is UICollectionViewFlowLayout,
              // A resize in progress restores the page itself.
              pageIndexBeforeResize == nil
        else { return }

        if collectionView.isDragging || collectionView.isDecelerating || isProgrammaticScrollAnimating {
            needsPageAlignment = true
        } else {
            restorePage(currentPageIndex)
        }
    }

    /// Called when a scroll ends. Aligns the page if the safe area changed
    /// during the scroll.
    internal func alignPageIfNeeded() {
        guard needsPageAlignment else { return }
        restorePage(currentPageIndex)
    }

    /// Moves to the given page without reporting a page change.
    private func restorePage(_ page: Int) {
        needsPageAlignment = false
        isRestoringPage = true
        let itemCount = viewModel?.sections.first?.items.count ?? 0
        if let collectionView, itemCount > 0 {
            currentPageIndex = min(page, itemCount - 1)
            pendingPageOffset = 0
            collectionView.setContentOffset(toPage: currentPageIndex, itemCount: itemCount)
        }
        isRestoringPage = false

        // The move may have stopped an animation that was going to schedule
        // the next tick when it ended.
        if isAutoRolling, !hasPendingAutoRollingTick {
            scheduleAutoRolling()
        }
    }

    // MARK: - Presentation

    /// Applies the current snapshot to the diffable data source.
    ///
    /// Only applies when using the `.diffable` data source mode. Has no effect
    /// in traditional mode.
    ///
    /// - Parameter animated: Whether to animate the changes.
    @available(iOS 13.0, *)
    internal func applySnapshot(animated: Bool) {
        guard dataSourceMode == .diffable else { return }
        diffableSupportCore?.applySnapshot(animated: animated)
    }

    /// Applies a section snapshot for a specific section.
    ///
    /// The section's items in `viewModel` are replaced first, so the view
    /// model (used by delegate callbacks and later snapshot applies) keeps
    /// matching what the collection view shows, and new cell types are
    /// registered before they are dequeued.
    @available(iOS 14.0, *)
    internal func applySectionSnapshot(
        _ items: [CellInfo],
        to section: SectionInfo,
        animated: Bool
    ) {
        guard dataSourceMode == .diffable,
              var newViewModel = viewModel,
              let index = newViewModel.sections.firstIndex(of: section)
        else { return }
        newViewModel[index].items = items
        updateViewModel(newViewModel)
        // Items may have been swapped for the instances already shown.
        let updatedSection = viewModel?.sections[safe: index] ?? newViewModel[index]
        // A collapsed section keeps the new items hidden until it expands.
        let shownItems = updatedSection.isCollapsed ? [] : updatedSection.items
        diffableSupportCore?.applySectionSnapshot(shownItems, to: updatedSection, animated: animated)
    }

    // MARK: - iOS 15+ Features

    /// Reconfigures cells without reloading them.
    @available(iOS 15.0, *)
    internal func reconfigureItems(_ identifiers: [CellInfo]) {
        guard dataSourceMode == .diffable else { return }
        diffableSupportCore?.reconfigureItems(identifiers)
    }

    /// Applies the snapshot using a full reload without diffing.
    @available(iOS 15.0, *)
    internal func applySnapshotUsingReloadData() {
        guard dataSourceMode == .diffable else { return }
        diffableSupportCore?.applySnapshotUsingReloadData()
    }

    // MARK: - Paging Actions

    /// Scrolls to the next page programmatically.
    ///
    /// Cancels the pending auto-rolling tick; auto-rolling resumes after the
    /// move completes. If an animation is already in progress, the request
    /// is queued.
    ///
    /// - Parameter animated: Whether to animate the transition.
    internal func moveToNextPage(animated: Bool) {
        guard let collectionView else { return }
        cancelAutoRolling()
        endStaleProgrammaticScrollIfNeeded()
        if isProgrammaticScrollAnimating {
            pendingPageOffset += 1
            return
        }
        isProgrammaticScrollAnimating = true
        collectionView.scrollPages(by: 1, animated: animated)
        if !isProgrammaticScrollAnimating {
            isPageAppearancePending = false
            scheduleAutoRolling()
        }
    }

    /// Scrolls to the previous page programmatically.
    ///
    /// Cancels the pending auto-rolling tick; auto-rolling resumes after the
    /// move completes. If an animation is already in progress, the request
    /// is queued.
    ///
    /// - Parameter animated: Whether to animate the transition.
    internal func moveToPreviousPage(animated: Bool) {
        guard let collectionView else { return }
        cancelAutoRolling()
        endStaleProgrammaticScrollIfNeeded()
        if isProgrammaticScrollAnimating {
            pendingPageOffset -= 1
            return
        }
        isProgrammaticScrollAnimating = true
        collectionView.scrollPages(by: -1, animated: animated)
        if !isProgrammaticScrollAnimating {
            isPageAppearancePending = false
            scheduleAutoRolling()
        }
    }

    /// Reports that the current page has appeared.
    internal func reportPageDidAppear() {
        isPageAppearancePending = false
        guard isPagingEnabled, let collectionView else { return }
        pageDidAppearBlock?(collectionView, currentPageIndex)
    }

    /// Reports the current page if its move was stopped before it could be
    /// reported. A drag or deceleration still going on reports it at its end.
    private func finishStoppedPageMove() {
        guard isPageAppearancePending, let collectionView,
              !collectionView.isDragging, !collectionView.isDecelerating
        else { return }
        reportPageDidAppear()
    }

    /// Marks the programmatic scroll animation as complete.
    internal func endProgrammaticScrollAnimating() {
        isProgrammaticScrollAnimating = false
    }
}

// MARK: - CollectionViewObserverView

/// A hidden view that reports size and window changes of the collection view
/// it is added to.
///
/// `SSCollectionViewPresenter` is not a view, so it cannot override view
/// callbacks such as `didMoveToWindow()`. It adds this view to the collection
/// view instead. The view always has the collection view's size.
///
/// Changes go to the collection view's current `presenter`, looked up at the
/// time of the change, so one observer serves every presenter that is set up
/// on the collection view.
internal final class CollectionViewObserverView: UIView {
    /// Off until the view has been added, so the initial `addSubview`
    /// does not report.
    var isReporting: Bool = false

    private var presenter: SSCollectionViewPresenter? {
        isReporting ? (superview as? UICollectionView)?.presenter : nil
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isHidden = true
        isUserInteractionEnabled = false
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Set by autoresizing as soon as the collection view's size changes,
    /// before UIKit adjusts the content offset.
    override var frame: CGRect {
        didSet {
            guard frame.size != oldValue.size else { return }
            presenter?.collectionViewDidResize(from: oldValue.size, to: frame.size)
        }
    }

    /// Runs after the collection view has laid out its items for the new size.
    override func layoutSubviews() {
        super.layoutSubviews()
        presenter?.collectionViewDidLayout()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        presenter?.collectionViewDidMoveToWindow(window)
    }
}
