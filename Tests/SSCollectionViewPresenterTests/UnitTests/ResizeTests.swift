//
//  ResizeTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2026/10/12.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

/// A cell as wide as its container.
private final class FullWidthCell: UICollectionViewCell, SSCollectionViewCellProtocol {
    static func size(with input: TestBanner?, constrainedTo parentSize: CGSize?) -> CGSize? {
        CGSize(width: parentSize?.width ?? 0, height: 80)
    }

    var configurer: (FullWidthCell, TestBanner) -> Void { { _, _ in } }
}

/// A cell with a fixed width, smaller than its container.
private final class FixedWidthCell: UICollectionViewCell, SSCollectionViewCellProtocol {
    static func size(with input: TestBanner?, constrainedTo parentSize: CGSize?) -> CGSize? {
        CGSize(width: 240, height: 80)
    }

    var configurer: (FixedWidthCell, TestBanner) -> Void { { _, _ in } }
}

/// A cell as tall as its container.
private final class FullHeightCell: UICollectionViewCell, SSCollectionViewCellProtocol {
    static func size(with input: TestBanner?, constrainedTo parentSize: CGSize?) -> CGSize? {
        CGSize(width: 100, height: parentSize?.height ?? 0)
    }

    var configurer: (FullHeightCell, TestBanner) -> Void { { _, _ in } }
}

/// A cell as large as its container.
private final class FullSizeCell: UICollectionViewCell, SSCollectionViewCellProtocol {
    static func size(with input: TestBanner?, constrainedTo parentSize: CGSize?) -> CGSize? {
        parentSize
    }

    var configurer: (FullSizeCell, TestBanner) -> Void { { _, _ in } }
}

/// The collection view's size changes while it is on screen: rotation,
/// Split View, or a foldable device that opens and closes.
@MainActor
final class ResizeTests: XCTestCase {
    private typealias Config = SSCollectionViewPresenter.PagingConfiguration

    private var window: UIWindow?

    private let closedWidth: CGFloat = 382
    private let openWidth: CGFloat = 867

    override func tearDown() {
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func attach(_ cv: UICollectionView) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1000, height: 1000))
        window.addSubview(cv)
        window.makeKeyAndVisible()
        self.window = window
        settle(cv)
    }

    private func settle(_ cv: UICollectionView) {
        cv.layoutIfNeeded()
        drainMainQueue()
        cv.layoutIfNeeded()
    }

    private func makeCarousel<V: SSCollectionViewCellProtocol>(
        _ cellType: V.Type,
        config: Config?,
        dataSourceMode: SSCollectionViewPresenter.DataSourceMode = .traditional
    ) -> UICollectionView where V.Input == TestBanner {
        let cv = makeCollectionView(
            frame: CGRect(x: 0, y: 0, width: closedWidth, height: 100),
            dataSourceMode: dataSourceMode
        )
        (cv.collectionViewLayout as? UICollectionViewFlowLayout)?.scrollDirection = .horizontal
        if let config { cv.ss.setPagingEnabled(config) }
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.minimumLineSpacing(0)
                builder.cells(makeSampleBanners(6), cellType: cellType)
            }
        }
        if dataSourceMode == .diffable {
            cv.ss.applySnapshot(animated: false)
        } else {
            cv.reloadData()
        }
        attach(cv)
        return cv
    }

    private func moveToNextPage(_ cv: UICollectionView, times: Int) {
        for _ in 0..<times { cv.ss.moveToNextPage(animated: false) }
        settle(cv)
    }

    private func resize(_ cv: UICollectionView, width: CGFloat) {
        cv.frame.size.width = width
        settle(cv)
    }

    /// The visible cell nearest to the center: its data index (infinite
    /// paging copies removed) and its frame on screen.
    private func centerCell(of cv: UICollectionView) throws -> (item: Int, frame: CGRect) {
        let cell = try XCTUnwrap(cv.visibleCells.min {
            abs($0.center.x - cv.bounds.midX) < abs($1.center.x - cv.bounds.midX)
        })
        let indexPath = try XCTUnwrap(cv.indexPath(for: cell))
        return (indexPath.item % 6, cell.frame.offsetBy(dx: -cv.contentOffset.x, dy: -cv.contentOffset.y))
    }

    // MARK: - Paging

    func test_full_width_page_fills_new_width_and_stays_current() throws {
        let cases: [(String, Config, SSCollectionViewPresenter.DataSourceMode)] = [
            ("plain", Config(), .traditional),
            ("infinite", Config(isInfinitePage: true), .traditional),
            ("centered", Config(isAlignCenter: true), .traditional),
            ("diffable", Config(isLooping: true), .diffable)
        ]
        for (name, config, mode) in cases {
            // Given
            let cv = makeCarousel(FullWidthCell.self, config: config, dataSourceMode: mode)
            moveToNextPage(cv, times: 3)
            var pages: [Int] = []
            cv.ss.onPageWillAppear { _, page in pages.append(page) }

            for width in [openWidth, closedWidth] {
                // When
                resize(cv, width: width)

                // Then
                let center = try centerCell(of: cv)
                XCTAssertEqual(center.item, 3, "\(name) \(width)")
                XCTAssertEqual(center.frame.minX, 0, accuracy: 0.5, "\(name) \(width)")
                XCTAssertEqual(center.frame.width, width, accuracy: 0.5, "\(name) \(width)")
                XCTAssertEqual(cv.presenter?.currentPageIndex, 3, "\(name) \(width)")
            }
            XCTAssertEqual(pages, [], "\(name): a resize is not a page change")

            // When — paging goes on from the restored page
            moveToNextPage(cv, times: 1)

            // Then
            XCTAssertEqual(try centerCell(of: cv).item, 4, name)
        }
    }

    func test_centered_page_with_fixed_width_stays_centered() throws {
        // Given
        let cv = makeCarousel(FixedWidthCell.self, config: Config(isAlignCenter: true, isInfinitePage: true))
        moveToNextPage(cv, times: 3)

        for width in [openWidth, closedWidth] {
            // When
            resize(cv, width: width)

            // Then
            let center = try centerCell(of: cv)
            XCTAssertEqual(center.item, 3)
            XCTAssertEqual(center.frame.midX, width / 2, accuracy: 0.5)
        }
    }

    func test_page_survives_a_width_that_shows_several_pages() {
        // Given
        let cv = makeCarousel(FixedWidthCell.self, config: Config())
        moveToNextPage(cv, times: 4)
        XCTAssertEqual(cv.presenter?.currentPageIndex, 4)

        // When — while open the offset cannot reach page 4
        resize(cv, width: openWidth)
        XCTAssertEqual(cv.contentOffset.x, 240 * 6 - openWidth, accuracy: 0.5)
        resize(cv, width: closedWidth)

        // Then
        XCTAssertEqual(cv.presenter?.currentPageIndex, 4)
        XCTAssertEqual(cv.contentOffset.x, 240 * 4, accuracy: 0.5)
    }

    func test_resize_with_auto_layout_keeps_page() throws {
        // Given
        let cv = makeCarousel(FullWidthCell.self, config: Config(isInfinitePage: true))
        moveToNextPage(cv, times: 2)
        let container = try XCTUnwrap(cv.superview)
        cv.translatesAutoresizingMaskIntoConstraints = false
        let width = cv.widthAnchor.constraint(equalToConstant: closedWidth)
        NSLayoutConstraint.activate([
            width,
            cv.heightAnchor.constraint(equalToConstant: 100),
            cv.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            cv.topAnchor.constraint(equalTo: container.topAnchor)
        ])
        container.layoutIfNeeded()

        // When
        width.constant = openWidth
        container.layoutIfNeeded()

        // Then
        let center = try centerCell(of: cv)
        XCTAssertEqual(center.item, 2)
        XCTAssertEqual(center.frame, CGRect(x: 0, y: 10, width: openWidth, height: 80))
    }

    func test_resize_during_page_animation_keeps_auto_rolling() throws {
        // Given — a manual move cancels the pending tick
        let cv = makeCarousel(FullWidthCell.self, config: Config(isInfinitePage: true, isAutoRolling: true))
        cv.ss.moveToNextPage(animated: true)
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)

        // When
        resize(cv, width: openWidth)

        // Then
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
        XCTAssertFalse(cv.presenter?.isProgrammaticScrollAnimating ?? true)
        XCTAssertFalse(cv.presenter?.isRestoringPage ?? true)
        XCTAssertEqual(try centerCell(of: cv).frame.minX, 0, accuracy: 0.5)
    }

    func test_continuous_resize_postpones_auto_rolling() {
        // Given
        let cv = makeCarousel(
            FullWidthCell.self,
            config: Config(isInfinitePage: true, isAutoRolling: true, autoRollingTimeInterval: 0.5)
        )
        var appearingPages: [Int] = []
        cv.ss.onPageWillAppear { _, page in appearingPages.append(page) }
        var didRoll = false

        // When — the size keeps changing for longer than two intervals
        for step in 1...12 {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
            didRoll = didRoll || cv.presenter?.isProgrammaticScrollAnimating ?? true
            resize(cv, width: openWidth - CGFloat(step) * 20)
        }

        // Then
        XCTAssertFalse(didRoll)
        XCTAssertEqual(appearingPages, [])

        // When — the size stays the same for one interval
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))

        // Then
        XCTAssertTrue(cv.presenter?.isProgrammaticScrollAnimating ?? false)
    }

    func test_resize_during_page_animation_reports_appeared_page_once() {
        for (progress, expected) in [(0.3, []), (0.7, [1])] as [(CGFloat, [Int])] {
            // Given — scroll animations do not run in unit tests, so the
            // offset is moved by hand
            let cv = makeCarousel(FullWidthCell.self, config: Config(isInfinitePage: true))
            var appearedPages: [Int] = []
            cv.ss.onPageDidAppear { _, page in appearedPages.append(page) }
            cv.ss.moveToNextPage(animated: true)
            cv.contentOffset.x += closedWidth * progress

            // When
            resize(cv, width: openWidth)
            resize(cv, width: closedWidth)

            // Then
            XCTAssertEqual(appearedPages, expected, "\(progress)")
        }
    }

    func test_item_count_change_during_page_animation_reports_appeared_page_once() throws {
        // Given
        let cv = makeCarousel(FullWidthCell.self, config: Config(isInfinitePage: true))
        let presenter = try XCTUnwrap(cv.presenter)
        var appearedPages: [Int] = []
        cv.ss.onPageDidAppear { _, page in appearedPages.append(page) }
        cv.ss.moveToNextPage(animated: true)
        cv.contentOffset.x += closedWidth * 0.7

        // When — an incremental change, which does not report pages itself
        var viewModel = try XCTUnwrap(presenter.viewModel)
        viewModel.sections[0].items.removeLast()
        presenter.viewModel = viewModel
        cv.reloadData()
        settle(cv)

        // Then
        XCTAssertEqual(presenter.currentPageIndex, 1)
        XCTAssertEqual(appearedPages, [1])
    }

    func test_resize_after_move_without_animation_reports_nothing() {
        // Given
        let cv = makeCarousel(FullWidthCell.self, config: Config(isInfinitePage: true))
        moveToNextPage(cv, times: 1)
        var appearedPages: [Int] = []
        cv.ss.onPageDidAppear { _, page in appearedPages.append(page) }

        // When
        resize(cv, width: openWidth)

        // Then
        XCTAssertEqual(appearedPages, [])
    }

    func test_first_sizing_after_data_shows_first_page() throws {
        // Given — set up before the collection view has a size
        let cv = makeCarousel(FullWidthCell.self, config: Config(isInfinitePage: true))
        cv.frame = .zero
        settle(cv)

        // When
        cv.frame = CGRect(x: 0, y: 0, width: closedWidth, height: 100)
        settle(cv)

        // Then
        let center = try centerCell(of: cv)
        XCTAssertEqual(center.item, 0)
        XCTAssertEqual(center.frame.minX, 0, accuracy: 0.5)
    }

    // MARK: - Safe Area

    /// Places a carousel edge to edge in a view controller whose safe area
    /// is inset on the right.
    private func makeEdgeToEdgeCarousel(
        config: Config
    ) throws -> (cv: UICollectionView, viewController: UIViewController) {
        let cv = makeCarousel(FullWidthCell.self, config: config)
        let viewController = UIViewController()
        let window = try XCTUnwrap(window)
        window.rootViewController = viewController
        window.layoutIfNeeded()
        cv.frame = CGRect(x: 0, y: 200, width: window.bounds.width, height: 100)
        viewController.view.addSubview(cv)
        viewController.additionalSafeAreaInsets.right = 84
        settle(cv)
        return (cv, viewController)
    }

    private func moveSafeAreaToLeft(_ viewController: UIViewController, _ cv: UICollectionView) {
        viewController.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 84, bottom: 0, right: 0)
        viewController.view.layoutIfNeeded()
        XCTAssertEqual(cv.adjustedContentInset.left, 84)
    }

    func test_safe_area_change_without_resize_keeps_page_aligned() throws {
        for config in [Config(), Config(isInfinitePage: true), Config(isAlignCenter: true)] {
            // Given
            let (cv, viewController) = try makeEdgeToEdgeCarousel(config: config)
            moveToNextPage(cv, times: 3)
            var pages: [Int] = []
            cv.ss.onPageWillAppear { _, page in pages.append(page) }

            // When — turned from one landscape side to the other
            moveSafeAreaToLeft(viewController, cv)
            settle(cv)

            // Then
            let center = try centerCell(of: cv)
            XCTAssertEqual(center.item, 3)
            XCTAssertEqual(center.frame.minX, 0, accuracy: 0.5)
            XCTAssertEqual(pages, [])
        }
    }

    func test_hiding_navigation_bar_keeps_vertical_page_aligned() throws {
        for config in [Config(), Config(isInfinitePage: true), Config(isAlignCenter: true)] {
            // Given — full-size pages under a navigation bar
            let cv = makeCollectionView(frame: CGRect(x: 0, y: 0, width: closedWidth, height: 600))
            cv.ss.setPagingEnabled(config)
            _ = cv.ss.buildViewModel { builder in
                builder.section {
                    builder.minimumLineSpacing(0)
                    builder.cells(makeSampleBanners(6), cellType: FullSizeCell.self)
                }
            }
            cv.reloadData()
            attach(cv)
            let viewController = UIViewController()
            let navigationController = UINavigationController(rootViewController: viewController)
            let window = try XCTUnwrap(window)
            window.rootViewController = navigationController
            window.layoutIfNeeded()
            cv.frame = viewController.view.bounds
            viewController.view.addSubview(cv)
            settle(cv)
            moveToNextPage(cv, times: 2)

            for isHidden in [true, false] {
                // When
                let inset = cv.adjustedContentInset.top
                navigationController.setNavigationBarHidden(isHidden, animated: false)
                window.layoutIfNeeded()
                settle(cv)

                // Then
                XCTAssertNotEqual(cv.adjustedContentInset.top, inset)
                let center = try centerCell(of: cv)
                XCTAssertEqual(center.item, 2)
                XCTAssertEqual(center.frame.minY, 0, accuracy: 0.5)
            }
        }
    }

    func test_safe_area_change_during_page_animation_aligns_when_it_ends() throws {
        // Given — scroll animations do not run in unit tests, so the
        // animation is stopped at an offset between two pages by hand
        let (cv, viewController) = try makeEdgeToEdgeCarousel(
            config: Config(isInfinitePage: true, isAutoRolling: true)
        )
        let presenter = try XCTUnwrap(cv.presenter)
        cv.ss.moveToNextPage(animated: true)
        XCTAssertTrue(presenter.isProgrammaticScrollAnimating)
        cv.contentOffset.x += cv.bounds.width * 0.7

        // When
        let offset = cv.contentOffset.x
        moveSafeAreaToLeft(viewController, cv)

        // Then — the running animation is left alone
        XCTAssertEqual(cv.contentOffset.x, offset, accuracy: 84.5)
        XCTAssertTrue(presenter.isProgrammaticScrollAnimating)

        // When
        presenter.scrollViewDidEndScrollingAnimation(cv)
        settle(cv)

        // Then
        let center = try centerCell(of: cv)
        XCTAssertEqual(center.item, 1)
        XCTAssertEqual(center.frame.minX, 0, accuracy: 0.5)
        XCTAssertTrue(presenter.hasPendingAutoRollingTick)
    }

    func test_content_inset_change_does_not_move_page() throws {
        // Given
        let (cv, _) = try makeEdgeToEdgeCarousel(config: Config())
        cv.contentOffset.x = -60

        // When — a pull to refresh keeps its space open
        cv.contentInset.left = 60
        settle(cv)

        // Then
        XCTAssertEqual(cv.contentOffset.x, -60, accuracy: 0.5)
    }

    /// Items keep the full width when an edge-to-edge list gets narrower and
    /// the side safe area stays, as on the right side of a split screen.
    func test_narrower_list_with_side_safe_area_fills_width() throws {
        for (columns, config) in [(3, nil), (1, Config())] as [(Int, Config?)] {
            // Given
            let cv = makeCollectionView(frame: CGRect(x: 0, y: 0, width: openWidth, height: 300))
            if let config { cv.ss.setPagingEnabled(config) }
            _ = cv.ss.buildViewModel { builder in
                builder.section {
                    if columns > 1 { builder.gridColumnCount(columns) }
                    builder.minimumLineSpacing(0)
                    builder.cells(makeSampleBanners(6), cellType: FullSizeCell.self)
                }
            }
            cv.reloadData()
            attach(cv)
            let viewController = UIViewController()
            let window = try XCTUnwrap(window)
            window.frame.size.width = openWidth
            window.rootViewController = viewController
            viewController.additionalSafeAreaInsets.right = 84
            viewController.view.addSubview(cv)
            cv.frame = CGRect(x: 0, y: 200, width: openWidth, height: 300)
            cv.autoresizingMask = .flexibleWidth
            window.layoutIfNeeded()
            settle(cv)

            // When — one step, then little by little as in a live resize
            for width in [closedWidth] + stride(from: openWidth, through: closedWidth, by: -23) {
                window.frame.size.width = width
                window.layoutIfNeeded()

                // Then
                let row = cv.visibleCells.map(\.frame).filter { $0.minY == cv.contentOffset.y }
                XCTAssertEqual(row.count, columns, "\(columns) columns, \(width)")
                XCTAssertEqual(row.map(\.minX).min() ?? -1, 0, accuracy: 0.5, "\(columns) columns, \(width)")
                XCTAssertEqual(row.map(\.maxX).max() ?? -1, width, accuracy: 0.5, "\(columns) columns, \(width)")
            }
        }
    }

    // MARK: - Without Paging

    func test_carousel_without_paging_resizes_cells() throws {
        // Given
        let cv = makeCarousel(FullWidthCell.self, config: nil)

        // When
        resize(cv, width: openWidth)

        // Then
        XCTAssertEqual(try centerCell(of: cv).frame.width, openWidth, accuracy: 0.5)
    }

    func test_grid_keeps_column_count() {
        for mode in [SSCollectionViewPresenter.DataSourceMode.traditional, .diffable] {
            // Given
            let cv = makeCollectionView(
                frame: CGRect(x: 0, y: 0, width: closedWidth, height: 600),
                dataSourceMode: mode
            )
            _ = cv.ss.buildViewModel { builder in
                builder.section {
                    builder.gridColumnCount(3)
                    builder.header(TestHeaderData(title: "Header"), viewType: TestHeaderView.self)
                    builder.cells(makeSampleBanners(9), cellType: FullWidthCell.self)
                }
            }
            if mode == .diffable { cv.ss.applySnapshot(animated: false) } else { cv.reloadData() }
            attach(cv)

            for width in [closedWidth, openWidth, closedWidth] {
                // When
                resize(cv, width: width)

                // Then
                let attrs = sortedCellAttributes(cv)
                XCTAssertEqual(attrs.filter { $0.frame.minY == attrs.first?.frame.minY }.count, 3, "\(mode) \(width)")
                XCTAssertEqual(attrs.first?.frame.width ?? 0, (width - 20) / 3, accuracy: 0.5, "\(mode) \(width)")
            }
        }
    }

    func test_height_only_change_resizes_items_only_when_paging() {
        for (isPaging, expected) in [(true, CGFloat(300)), (false, 600)] {
            // Given
            let cv = makeCollectionView(frame: CGRect(x: 0, y: 0, width: closedWidth, height: 600))
            if isPaging { cv.ss.setPagingEnabled(Config()) }
            _ = cv.ss.buildViewModel { builder in
                builder.section { builder.cells(makeSampleBanners(3), cellType: FullHeightCell.self) }
            }
            cv.reloadData()
            attach(cv)

            // When
            cv.frame.size.height = 300
            settle(cv)

            // Then
            XCTAssertEqual(sortedCellAttributes(cv).first?.frame.height, expected, "paging \(isPaging)")
        }
    }

    // MARK: - Observer View

    func test_flow_layout_has_one_observer_view_after_setting_up_again() {
        // Given
        let cv = makeCollectionView()

        // When
        cv.ss.setupPresenter()

        // Then
        XCTAssertEqual(cv.subviews.filter { $0 is CollectionViewObserverView }.count, 1)
    }
}
