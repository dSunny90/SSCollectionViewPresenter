//
//  PagingScrollTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2026/09/07.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

/// Scroll-driven paging: user swipes, page boundaries, looping and queued
/// programmatic moves.
///
/// Geometry: a 375x100 horizontal carousel of 375x100 pages with the flow
/// layout's 10pt spacing, so one page is 385pt and five pages end at 1540pt.
@MainActor
final class PagingScrollTests: XCTestCase {
    private var window: UIWindow?

    override func tearDown() {
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private let pageLength: CGFloat = 385
    private let lastPageOffset: CGFloat = 385 * 4

    private func makeCarousel(
        itemCount: Int = 5,
        config: SSCollectionViewPresenter.PagingConfiguration = .init()
    ) -> UICollectionView {
        let cv = makeCollectionView(frame: CGRect(x: 0, y: 0, width: 375, height: 100))
        (cv.collectionViewLayout as? UICollectionViewFlowLayout)?.scrollDirection = .horizontal
        cv.ss.setPagingEnabled(config)
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(itemCount), cellType: TestBannerCell.self)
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

    /// Runs `scrollViewWillEndDragging` and returns the target x offset the
    /// presenter chose.
    private func targetOffsetX(
        of cv: UICollectionView,
        from offsetX: CGFloat,
        velocityX: CGFloat
    ) -> CGFloat {
        cv.contentOffset = CGPoint(x: offsetX, y: 0)
        var target = cv.contentOffset
        withUnsafeMutablePointer(to: &target) { pointer in
            cv.presenter?.scrollViewWillEndDragging(
                cv,
                withVelocity: CGPoint(x: velocityX, y: 0),
                targetContentOffset: pointer
            )
        }
        return target.x
    }

    // MARK: - Swipe Target

    func test_swipe_without_velocity_snaps_to_nearest_page() {
        // Given
        let cv = makeCarousel()

        // When / Then — 0.78 page rounds up, 0.39 page rounds down
        XCTAssertEqual(targetOffsetX(of: cv, from: 300, velocityX: 0), pageLength, accuracy: 0.5)
        XCTAssertEqual(targetOffsetX(of: cv, from: 150, velocityX: 0), 0, accuracy: 0.5)
    }

    func test_swipe_with_velocity_moves_in_its_direction() {
        // Given
        let cv = makeCarousel()

        // When / Then — a small forward flick from 0.26 page goes to page 1,
        // a small backward flick from 1.8 pages goes to page 1
        XCTAssertEqual(targetOffsetX(of: cv, from: 100, velocityX: 0.1), pageLength, accuracy: 0.5)
        XCTAssertEqual(targetOffsetX(of: cv, from: 700, velocityX: -0.1), pageLength, accuracy: 0.5)
    }

    func test_fast_swipe_is_clamped_to_first_and_last_page() {
        // Given
        let cv = makeCarousel()

        // When / Then
        XCTAssertEqual(targetOffsetX(of: cv, from: 1500, velocityX: 5), lastPageOffset, accuracy: 0.5)
        XCTAssertEqual(targetOffsetX(of: cv, from: 200, velocityX: -5), 0, accuracy: 0.5)
    }

    func test_swipe_target_is_not_changed_without_paging() {
        // Given — a carousel with paging turned off
        let cv = makeCarousel(config: .init(isEnabled: false))

        // When
        let target = targetOffsetX(of: cv, from: 300, velocityX: 0)

        // Then
        XCTAssertEqual(target, 300, accuracy: 0.5)
    }

    // MARK: - End of Swipe

    func test_drag_end_without_deceleration_reports_page_and_restarts_auto_rolling() {
        // Given
        let cv = makeCarousel(config: .init(isAutoRolling: true))
        cv.presenter?.scrollViewWillBeginDragging(cv)
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)
        var appearedPages: [Int] = []
        cv.ss.onPageDidAppear { _, page in appearedPages.append(page) }

        // When
        cv.contentOffset = CGPoint(x: pageLength * 2, y: 0)
        cv.presenter?.scrollViewDidEndDragging(cv, willDecelerate: false)

        // Then
        XCTAssertEqual(appearedPages, [2])
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
    }

    func test_drag_end_with_deceleration_waits_for_deceleration_to_end() {
        // Given
        let cv = makeCarousel(config: .init(isAutoRolling: true))
        cv.presenter?.scrollViewWillBeginDragging(cv)
        var appearedPages: [Int] = []
        cv.ss.onPageDidAppear { _, page in appearedPages.append(page) }

        // When
        cv.contentOffset = CGPoint(x: pageLength, y: 0)
        cv.presenter?.scrollViewDidEndDragging(cv, willDecelerate: true)

        // Then
        XCTAssertEqual(appearedPages, [])
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)
    }

    // MARK: - Infinite Remap After Swipe

    /// With infinite paging the five pages are laid out three times; each
    /// copy is 1925pt long, so the middle copy spans 1925..<3850.
    func test_swipe_into_first_copy_is_remapped_to_middle_copy() {
        // Given
        let cv = makeCarousel(config: .init(isInfinitePage: true))

        // When — a swipe ends on page 1 of the first copy
        cv.contentOffset = CGPoint(x: pageLength, y: 0)
        cv.presenter?.scrollViewDidEndDecelerating(cv)

        // Then — same page, middle copy
        XCTAssertEqual(cv.contentOffset.x, pageLength * 6, accuracy: 0.5)
        XCTAssertEqual(cv.presenter?.currentPageIndex, 1)
    }

    func test_swipe_into_last_copy_is_remapped_to_middle_copy() {
        // Given
        let cv = makeCarousel(config: .init(isInfinitePage: true))

        // When — a swipe ends on page 1 of the last copy
        cv.contentOffset = CGPoint(x: pageLength * 11, y: 0)
        cv.presenter?.scrollViewDidEndDecelerating(cv)

        // Then
        XCTAssertEqual(cv.contentOffset.x, pageLength * 6, accuracy: 0.5)
        XCTAssertEqual(cv.presenter?.currentPageIndex, 1)
    }

    // MARK: - Page Boundaries

    func test_next_page_at_last_page_stays_without_looping() {
        // Given
        let cv = makeCarousel()
        cv.contentOffset = CGPoint(x: lastPageOffset, y: 0)

        // When
        cv.presenter?.moveToNextPage(animated: false)

        // Then
        XCTAssertEqual(cv.contentOffset.x, lastPageOffset, accuracy: 0.5)
        XCTAssertFalse(cv.presenter?.isProgrammaticScrollAnimating ?? true)
    }

    func test_previous_page_at_first_page_stays_without_looping() {
        // Given
        let cv = makeCarousel()

        // When
        cv.presenter?.moveToPreviousPage(animated: false)

        // Then
        XCTAssertEqual(cv.contentOffset.x, 0, accuracy: 0.5)
        XCTAssertFalse(cv.presenter?.isProgrammaticScrollAnimating ?? true)
    }

    func test_pulling_back_first_page_does_not_report_negative_page() {
        // Given
        let cv = makeCarousel()
        var appearingPages: [Int] = []
        cv.ss.onPageWillAppear { _, page in appearingPages.append(page) }

        // When — pulled back by more than half a page
        cv.contentOffset = CGPoint(x: -pageLength * 0.6, y: 0)
        cv.presenter?.scrollViewDidScroll(cv)

        // Then
        XCTAssertEqual(cv.presenter?.currentPageIndex, 0)
        XCTAssertEqual(appearingPages, [])
    }

    func test_next_page_near_end_goes_to_last_page() {
        // Given
        let cv = makeCarousel()

        // When / Then — one page from 1200 would pass the end
        cv.contentOffset = CGPoint(x: 1200, y: 0)
        cv.presenter?.moveToNextPage(animated: false)
        XCTAssertEqual(cv.contentOffset.x, lastPageOffset, accuracy: 0.5)

        // When / Then — one page from 1000 would stop less than half a page
        // before the end
        cv.contentOffset = CGPoint(x: 1000, y: 0)
        cv.presenter?.moveToNextPage(animated: false)
        XCTAssertEqual(cv.contentOffset.x, lastPageOffset, accuracy: 0.5)
    }

    func test_previous_page_near_start_goes_to_first_page() {
        // Given
        let cv = makeCarousel()

        // When / Then — one page back from 300 would pass the start
        cv.contentOffset = CGPoint(x: 300, y: 0)
        cv.presenter?.moveToPreviousPage(animated: false)
        XCTAssertEqual(cv.contentOffset.x, 0, accuracy: 0.5)

        // When / Then — one page back from 500 would stop less than half a
        // page after the start
        cv.contentOffset = CGPoint(x: 500, y: 0)
        cv.presenter?.moveToPreviousPage(animated: false)
        XCTAssertEqual(cv.contentOffset.x, 0, accuracy: 0.5)
    }

    func test_center_aligned_move_from_between_pages_lands_on_a_page() {
        // Given — center alignment, offset part way into page 1
        let cv = makeCarousel(config: .init(isAlignCenter: true))
        cv.contentOffset = CGPoint(x: 200, y: 0)

        // When
        cv.presenter?.moveToNextPage(animated: false)

        // Then — snaps to page 1 first, then moves one page
        XCTAssertEqual(cv.contentOffset.x, pageLength * 2, accuracy: 0.5)
    }

    // MARK: - Looping

    func test_looping_next_page_at_last_page_goes_to_first_page() {
        // Given
        let cv = makeCarousel(config: .init(isLooping: true))
        cv.contentOffset = CGPoint(x: lastPageOffset, y: 0)

        // When
        cv.presenter?.moveToNextPage(animated: false)

        // Then
        XCTAssertEqual(cv.contentOffset.x, 0, accuracy: 0.5)
        XCTAssertEqual(cv.presenter?.currentPageIndex, 0)
    }

    func test_looping_previous_page_at_first_page_goes_to_last_page() {
        // Given
        let cv = makeCarousel(config: .init(isLooping: true))

        // When
        cv.presenter?.moveToPreviousPage(animated: false)

        // Then
        XCTAssertEqual(cv.contentOffset.x, lastPageOffset, accuracy: 0.5)
        XCTAssertEqual(cv.presenter?.currentPageIndex, 4)
    }

    // MARK: - Queued Moves

    func test_previous_page_requests_during_animation_are_queued() {
        // Given
        let cv = makeCarousel()
        cv.presenter?.isProgrammaticScrollAnimating = true

        // When
        cv.presenter?.moveToPreviousPage(animated: true)
        cv.presenter?.moveToPreviousPage(animated: true)

        // Then
        XCTAssertEqual(cv.presenter?.pendingPageOffset, -2)
        XCTAssertEqual(cv.contentOffset.x, 0, accuracy: 0.5)
    }

    func test_queued_moves_start_one_animation_when_scrolling_ends() {
        // Given — two queued moves while an animation runs on page 1
        let cv = makeCarousel()
        cv.contentOffset = CGPoint(x: pageLength, y: 0)
        cv.presenter?.isProgrammaticScrollAnimating = true
        cv.presenter?.moveToNextPage(animated: true)
        cv.presenter?.moveToNextPage(animated: true)
        var appearedPages: [Int] = []
        cv.ss.onPageDidAppear { _, page in appearedPages.append(page) }

        // When — the running animation ends
        cv.presenter?.scrollViewDidEndScrollingAnimation(cv)

        // Then — the queue is flushed into a new animation, and the page is
        // reported only when that one ends
        XCTAssertEqual(cv.presenter?.pendingPageOffset, 0)
        XCTAssertTrue(cv.presenter?.isProgrammaticScrollAnimating ?? false)
        XCTAssertEqual(appearedPages, [])
    }

    func test_queued_move_that_cannot_move_still_reports_page() {
        // Given — a queued backward move on the first page (no looping)
        let cv = makeCarousel()
        cv.presenter?.isProgrammaticScrollAnimating = true
        cv.presenter?.moveToPreviousPage(animated: true)
        var appearedPages: [Int] = []
        cv.ss.onPageDidAppear { _, page in appearedPages.append(page) }

        // When
        cv.presenter?.scrollViewDidEndScrollingAnimation(cv)

        // Then — nothing to animate, so the page is reported right away
        XCTAssertEqual(cv.presenter?.pendingPageOffset, 0)
        XCTAssertFalse(cv.presenter?.isProgrammaticScrollAnimating ?? true)
        XCTAssertEqual(appearedPages, [0])
    }
}
