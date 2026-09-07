//
//  PagingSetupTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2026/09/07.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

@MainActor
final class PagingSetupTests: XCTestCase {
    private var window: UIWindow?

    override func tearDown() {
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    /// Page offset of a 375pt-wide page with the flow layout's 10pt spacing.
    private let pageLength: CGFloat = 385

    private func makeAttachedCarousel(
        itemCount: Int = 5,
        dataSourceMode: SSCollectionViewPresenter.DataSourceMode = .traditional,
        config: SSCollectionViewPresenter.PagingConfiguration = .init(isAlignCenter: true)
    ) -> UICollectionView {
        let cv = makeCollectionView(
            frame: CGRect(x: 0, y: 0, width: 375, height: 100),
            dataSourceMode: dataSourceMode
        )
        (cv.collectionViewLayout as? UICollectionViewFlowLayout)?.scrollDirection = .horizontal
        cv.ss.setPagingEnabled(config)
        if itemCount > 0 {
            _ = cv.ss.buildViewModel { builder in
                builder.section {
                    builder.cells(makeSampleBanners(itemCount), cellType: TestBannerCell.self)
                }
            }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
        window.addSubview(cv)
        window.makeKeyAndVisible()
        self.window = window
        cv.reloadData()
        cv.layoutIfNeeded()
        drainMainQueue()
        return cv
    }

    private func reloadAndSettle(_ cv: UICollectionView) {
        cv.reloadData()
        cv.layoutIfNeeded()
        drainMainQueue()
    }

    // MARK: - Run Once per Data Change

    func test_paging_setup_completes_after_initial_layout() {
        // Given / When
        let cv = makeAttachedCarousel()

        // Then
        XCTAssertFalse(cv.presenter?.needsPagingSetup ?? true)
    }

    func test_reload_without_data_change_keeps_current_page() {
        // Given
        let cv = makeAttachedCarousel()
        cv.contentOffset = CGPoint(x: pageLength * 2, y: 0)

        // When
        reloadAndSettle(cv)

        // Then
        XCTAssertEqual(cv.contentOffset.x, pageLength * 2, accuracy: 0.5)
    }

    // MARK: - Data Changes

    func test_data_update_keeps_current_page_when_it_still_exists() {
        // Given
        let cv = makeAttachedCarousel()
        cv.contentOffset = CGPoint(x: pageLength * 2, y: 0)
        XCTAssertEqual(cv.presenter?.currentPageIndex, 2)

        // When
        cv.ss.appendItems(contentsOf: makeCellInfos(from: makeSampleBanners(2)), toSection: 0)
        reloadAndSettle(cv)

        // Then
        XCTAssertEqual(cv.contentOffset.x, pageLength * 2, accuracy: 0.5)
    }

    func test_data_update_moves_to_first_page_when_current_page_is_gone() {
        // Given
        let cv = makeAttachedCarousel()
        cv.contentOffset = CGPoint(x: pageLength * 4, y: 0)
        XCTAssertEqual(cv.presenter?.currentPageIndex, 4)

        // When
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self) }
        }
        reloadAndSettle(cv)

        // Then
        XCTAssertEqual(cv.contentOffset.x, 0, accuracy: 0.5)
    }

    // MARK: - Item Count Changes

    private func replaceItems(of cv: UICollectionView, count: Int) {
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(makeSampleBanners(count), cellType: TestBannerCell.self) }
        }
        reloadAndSettle(cv)
    }

    /// Data index of the item at the center of the collection view.
    private func shownItem(of cv: UICollectionView) -> Int? {
        let center = CGPoint(x: cv.contentOffset.x + cv.bounds.width / 2, y: cv.bounds.height / 2)
        guard let indexPath = cv.indexPathForItem(at: center),
              let count = cv.presenter?.viewModel?.sections.first?.items.count,
              count > 0
        else { return nil }
        return indexPath.item % count
    }

    func test_infinite_item_count_increase_keeps_shown_page() {
        // Given — 3 items, first page in the middle copy
        let cv = makeAttachedCarousel(itemCount: 3, config: .init(isInfinitePage: true))
        XCTAssertEqual(shownItem(of: cv), 0)

        // When
        replaceItems(of: cv, count: 6)

        // Then — the same offset would show item 3
        XCTAssertEqual(shownItem(of: cv), 0)
        XCTAssertEqual(cv.presenter?.currentPageIndex, 0)
        XCTAssertEqual(cv.contentOffset.x, pageLength * 6, accuracy: 0.5)
    }

    func test_infinite_item_count_decrease_keeps_shown_page() {
        // Given — 6 items, third page in the middle copy
        let cv = makeAttachedCarousel(itemCount: 6, config: .init(isInfinitePage: true))
        cv.contentOffset = CGPoint(x: pageLength * 8, y: 0)
        XCTAssertEqual(cv.presenter?.currentPageIndex, 2)

        // When
        replaceItems(of: cv, count: 4)

        // Then
        XCTAssertEqual(shownItem(of: cv), 2)
        XCTAssertEqual(cv.presenter?.currentPageIndex, 2)
        XCTAssertEqual(cv.contentOffset.x, pageLength * 6, accuracy: 0.5)
    }

    func test_infinite_page_that_is_gone_moves_to_first_page_and_reports_it() {
        // Given — 6 items, fifth page in the middle copy
        let cv = makeAttachedCarousel(itemCount: 6, config: .init(isInfinitePage: true))
        cv.contentOffset = CGPoint(x: pageLength * 10, y: 0)
        XCTAssertEqual(cv.presenter?.currentPageIndex, 4)
        var reportedPages: [Int] = []
        cv.ss.onPageDidAppear { _, page in reportedPages.append(page) }

        // When
        replaceItems(of: cv, count: 3)

        // Then
        XCTAssertEqual(shownItem(of: cv), 0)
        XCTAssertEqual(cv.presenter?.currentPageIndex, 0)
        XCTAssertEqual(reportedPages, [0])
    }

    func test_reload_does_not_move_collection_view_without_paging() {
        // Given — a plain vertical list
        let cv = makeCollectionView(frame: CGRect(x: 0, y: 0, width: 375, height: 300))
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(makeSampleBanners(10), cellType: TestBannerCell.self) }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
        window.addSubview(cv)
        window.makeKeyAndVisible()
        self.window = window
        reloadAndSettle(cv)
        cv.contentOffset = CGPoint(x: 0, y: 220)

        // When
        replaceItems(of: cv, count: 12)

        // Then
        XCTAssertEqual(cv.contentOffset.y, 220, accuracy: 0.5)
    }

    func test_first_load_after_empty_moves_to_first_page() {
        // Given — attached while empty, with a leftover offset
        let cv = makeAttachedCarousel(itemCount: 0)
        cv.contentOffset = CGPoint(x: pageLength * 2, y: 0)

        // When
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(makeSampleBanners(5), cellType: TestBannerCell.self) }
        }
        reloadAndSettle(cv)

        // Then
        XCTAssertEqual(cv.contentOffset.x, 0, accuracy: 0.5)
        XCTAssertFalse(cv.presenter?.needsPagingSetup ?? true)
    }

    // MARK: - Auto-Rolling

    func test_data_update_starts_auto_rolling_when_it_was_stopped() {
        // Given — auto-rolling on, but only one item, so nothing is scheduled
        let cv = makeAttachedCarousel(
            itemCount: 1,
            config: .init(isAutoRolling: true)
        )
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)

        // When
        cv.ss.appendItems(contentsOf: makeCellInfos(from: makeSampleBanners(2)), toSection: 0)
        reloadAndSettle(cv)

        // Then
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
    }

    // MARK: - Diffable

    func test_diffable_apply_runs_paging_setup_and_starts_auto_rolling() {
        // Given — on screen with auto-rolling on but no data yet
        let cv = makeAttachedCarousel(
            itemCount: 0,
            dataSourceMode: .diffable,
            config: .init(isAutoRolling: true)
        )
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)

        // When
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(makeSampleBanners(5), cellType: TestBannerCell.self) }
        }
        cv.ss.applySnapshot(animated: false)
        drainMainQueue()

        // Then
        XCTAssertFalse(cv.presenter?.needsPagingSetup ?? true)
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
    }

    // MARK: - Infinite Paging Support

    func test_infinite_paging_is_supported_only_with_traditional_data_source() {
        // The diffable data source cannot hold duplicated items, so setting
        // isInfinitePage there asserts and resets the flag (not exercised
        // here because the assertion stops debug test runs).
        XCTAssertTrue(SSCollectionViewPresenter.supportsInfinitePage(dataSourceMode: .traditional))
        XCTAssertFalse(SSCollectionViewPresenter.supportsInfinitePage(dataSourceMode: .diffable))
    }

    func test_traditional_data_source_keeps_infinite_paging_enabled() {
        // Given
        let cv = makeCollectionView()

        // When
        cv.ss.setPagingEnabled(.init(isInfinitePage: true))

        // Then
        XCTAssertEqual(cv.presenter?.isInfinitePage, true)
    }

    func test_diffable_data_source_keeps_looping_and_auto_rolling() {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)

        // When — the supported wrap-around options
        cv.ss.setPagingEnabled(.init(isLooping: true, isAutoRolling: true))

        // Then
        XCTAssertEqual(cv.presenter?.isLooping, true)
        XCTAssertEqual(cv.presenter?.isAutoRolling, true)
        XCTAssertEqual(cv.presenter?.isInfinitePage, false)
    }
}
