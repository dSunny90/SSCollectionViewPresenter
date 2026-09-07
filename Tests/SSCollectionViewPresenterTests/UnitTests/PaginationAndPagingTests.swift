//
//  PaginationAndPagingTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2024/06/11.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

@MainActor
final class PaginationAndPagingTests: XCTestCase {
    // MARK: - Pagination (onNextRequest / hasNext)

    func test_should_load_next_page_returns_false_when_has_next_is_false() {
        // Given
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel(page: 0, hasNext: false) { builder in
            builder.section { builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self) }
        }

        // Then
        XCTAssertFalse(cv.presenter?.shouldLoadNextPage() ?? true)
    }

    func test_first_page_is_requested_once_for_empty_model_with_has_next() {
        // Given
        let cv = makeCollectionView()
        var requestCount = 0
        cv.ss.onNextRequest { _ in requestCount += 1 }

        // When — repeated layout passes while the request is pending
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [], hasNext: true))
        for _ in 0..<3 {
            cv.reloadData()
            cv.layoutIfNeeded()
        }
        drainMainQueue()

        // Then
        XCTAssertEqual(requestCount, 1)
        XCTAssertTrue(cv.presenter?.isLoadingNextPage ?? false)
    }

    func test_first_page_is_requested_when_handler_is_registered_later() {
        // Given
        let cv = makeCollectionView()
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [], hasNext: true))
        var requestCount = 0

        // When
        cv.ss.onNextRequest { _ in requestCount += 1 }
        drainMainQueue()

        // Then
        XCTAssertEqual(requestCount, 1)
    }

    func test_internal_write_back_does_not_end_pending_request() {
        // Given — a next-page request is in flight
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel(hasNext: true) { builder in
            builder.section { builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self) }
        }
        cv.presenter?.isLoadingNextPage = true

        // When — selection clearing writes the view model back
        cv.ss.clearSelectedItems()

        // Then
        XCTAssertTrue(cv.presenter?.isLoadingNextPage ?? false)
    }

    func test_applying_response_through_ss_ends_pending_request() {
        // Given
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel(hasNext: true) { builder in
            builder.section { builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self) }
        }
        cv.presenter?.isLoadingNextPage = true

        // When
        _ = cv.ss.extendViewModel(page: 1, hasNext: false) { builder in
            builder.section { builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self) }
        }

        // Then
        XCTAssertFalse(cv.presenter?.isLoadingNextPage ?? true)
    }

    func test_finish_next_request_ends_pending_request() {
        // Given
        let cv = makeCollectionView()
        cv.presenter?.isLoadingNextPage = true

        // When
        cv.ss.finishNextRequest()

        // Then
        XCTAssertFalse(cv.presenter?.isLoadingNextPage ?? true)
    }

    // MARK: - Paging Configuration

    func test_paging_configuration_defaults() {
        // When
        let config = SSCollectionViewPresenter.PagingConfiguration()

        // Then
        XCTAssertTrue(config.isEnabled)
        XCTAssertFalse(config.isAlignCenter)
        XCTAssertFalse(config.isLooping)
        XCTAssertFalse(config.isInfinitePage)
        XCTAssertFalse(config.isAutoRolling)
        XCTAssertEqual(config.autoRollingTimeInterval, 3.0)
    }

    func test_set_paging_enabled_configures_presenter() {
        // Given
        let cv = makeCollectionView()

        // When
        cv.ss.setPagingEnabled(SSCollectionViewPresenter.PagingConfiguration(
            isAlignCenter: true,
            isLooping: true,
            isInfinitePage: true,
            isAutoRolling: true,
            autoRollingTimeInterval: 2.5
        ))

        // Then
        XCTAssertTrue(cv.presenter?.isCustomPagingEnabled ?? false)
        XCTAssertTrue(cv.presenter?.isAlignCenter ?? false)
        XCTAssertTrue(cv.presenter?.isLooping ?? false)
        XCTAssertTrue(cv.presenter?.isInfinitePage ?? false)
        XCTAssertTrue(cv.presenter?.isAutoRolling ?? false)
        XCTAssertEqual(cv.presenter?.pagingTimeInterval, 2.5)
    }

    // MARK: - Page Lifecycle Callbacks

    func test_page_callbacks_follow_drag_to_next_page() {
        // Given
        let (cv, window) = makeAttachedCarousel()
        defer { window.isHidden = true }
        var events: [String] = []
        cv.ss.onPageWillDisappear { _, index in events.append("willDisappear \(index)") }
        cv.ss.onPageDidDisappear { _, index in events.append("didDisappear \(index)") }
        cv.ss.onPageWillAppear { _, index in events.append("willAppear \(index)") }
        cv.ss.onPageDidAppear { _, index in events.append("didAppear \(index)") }

        // When — a drag starts, the offset reaches page 1, and scrolling stops
        cv.presenter?.scrollViewWillBeginDragging(cv)
        cv.contentOffset = CGPoint(x: 385, y: 0)
        cv.presenter?.scrollViewDidEndDecelerating(cv)

        // Then
        XCTAssertEqual(events, ["willDisappear 0", "didDisappear 0", "willAppear 1", "didAppear 1"])
        XCTAssertEqual(cv.presenter?.currentPageIndex, 1)
    }

    // MARK: - Infinite Scroll

    func test_infinite_scroll_triplicates_item_count() {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners(11)
        cv.ss.setPagingEnabled(SSCollectionViewPresenter.PagingConfiguration(isInfinitePage: true))
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(banners, cellType: TestBannerCell.self) }
        }
        cv.reloadData()

        // When
        let itemCount = cv.dataSource?.collectionView(cv, numberOfItemsInSection: 0)

        // Then
        XCTAssertEqual(itemCount, 11 * 3, "Infinite scroll should triplicate items")
    }

    func test_infinite_scroll_single_item_not_triplicated() {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners(1)
        cv.ss.setPagingEnabled(SSCollectionViewPresenter.PagingConfiguration(isInfinitePage: true))
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(banners, cellType: TestBannerCell.self) }
        }
        cv.reloadData()

        // When
        let itemCount = cv.dataSource?.collectionView(cv, numberOfItemsInSection: 0)

        // Then
        XCTAssertEqual(itemCount, 1, "Single item should not be triplicated")
    }

    // MARK: - Programmatic Paging

    /// A horizontal one-page carousel of 5 items attached to a window.
    private func makeAttachedCarousel() -> (UICollectionView, UIWindow) {
        let cv = makeCollectionView(frame: CGRect(x: 0, y: 0, width: 375, height: 100))
        (cv.collectionViewLayout as? UICollectionViewFlowLayout)?.scrollDirection = .horizontal
        cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(5), cellType: TestBannerCell.self)
            }
        }
        cv.ss.setPagingEnabled(SSCollectionViewPresenter.PagingConfiguration())
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
        window.addSubview(cv)
        window.makeKeyAndVisible()
        cv.reloadData()
        cv.layoutIfNeeded()
        return (cv, window)
    }

    func test_animated_move_to_next_page_sets_programmatic_scroll_flag() {
        // Given
        let (cv, window) = makeAttachedCarousel()

        // When
        cv.ss.moveToNextPage(animated: true)

        // Then
        XCTAssertTrue(cv.presenter?.isProgrammaticScrollAnimating ?? false)
        withExtendedLifetime(window) {}
    }

    func test_animated_move_to_previous_page_sets_programmatic_scroll_flag() {
        // Given
        let (cv, window) = makeAttachedCarousel()
        cv.contentOffset = CGPoint(x: 385 * 2, y: 0)

        // When
        cv.ss.moveToPreviousPage(animated: true)

        // Then
        XCTAssertTrue(cv.presenter?.isProgrammaticScrollAnimating ?? false)
        withExtendedLifetime(window) {}
    }

    func test_non_animated_move_to_next_page_clears_programmatic_scroll_flag() {
        // Given
        let (cv, window) = makeAttachedCarousel()

        // When
        cv.ss.moveToNextPage(animated: false)

        // Then — no animation, so no didEndScrollingAnimation will clear it later
        XCTAssertFalse(cv.presenter?.isProgrammaticScrollAnimating ?? true)
        XCTAssertEqual(cv.contentOffset.x, 385, accuracy: 0.5)
        withExtendedLifetime(window) {}
    }

    func test_non_animated_move_does_not_block_following_moves() {
        // Given
        let (cv, window) = makeAttachedCarousel()
        cv.ss.moveToNextPage(animated: false)

        // When
        cv.ss.moveToNextPage(animated: false)

        // Then — the second move ran instead of being queued forever
        XCTAssertEqual(cv.presenter?.pendingPageOffset, 0)
        XCTAssertEqual(cv.contentOffset.x, 385 * 2, accuracy: 0.5)
        withExtendedLifetime(window) {}
    }

    func test_pending_page_offset_queued_during_animation() {
        // Given
        let cv = makeCollectionView()
        cv.ss.setPagingEnabled(SSCollectionViewPresenter.PagingConfiguration(isAlignCenter: true))
        cv.presenter?.isProgrammaticScrollAnimating = true

        // When — two additional next requests during animation
        cv.presenter?.moveToNextPage(animated: true)
        cv.presenter?.moveToNextPage(animated: true)

        // Then
        XCTAssertEqual(cv.presenter?.pendingPageOffset, 2)
    }
}
