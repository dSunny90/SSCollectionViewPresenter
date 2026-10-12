//
//  AutoRollingTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2026/09/07.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

@MainActor
final class AutoRollingTests: XCTestCase {
    private var window: UIWindow?

    override func tearDown() {
        window?.rootViewController?.dismiss(animated: false)
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    /// A horizontal one-page carousel (375x100 pages, 10pt line spacing).
    private func makeCarousel(
        itemCount: Int = 5,
        isAutoRolling: Bool = false,
        interval: TimeInterval = 3.0
    ) -> UICollectionView {
        let cv = makeCollectionView(frame: CGRect(x: 0, y: 0, width: 375, height: 100))
        (cv.collectionViewLayout as? UICollectionViewFlowLayout)?.scrollDirection = .horizontal
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(itemCount), cellType: TestBannerCell.self)
            }
        }
        cv.ss.setPagingEnabled(SSCollectionViewPresenter.PagingConfiguration(
            isAutoRolling: isAutoRolling,
            autoRollingTimeInterval: interval
        ))
        return cv
    }

    private func attach(_ cv: UICollectionView) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
        window.addSubview(cv)
        window.makeKeyAndVisible()
        cv.reloadData()
        cv.layoutIfNeeded()
        self.window = window
    }

    private func makeAttachedCarousel(
        itemCount: Int = 5,
        isAutoRolling: Bool = true,
        interval: TimeInterval = 3.0
    ) -> UICollectionView {
        let cv = makeCarousel(itemCount: itemCount, isAutoRolling: isAutoRolling, interval: interval)
        attach(cv)
        return cv
    }

    // MARK: - Single Entry Point

    func test_enabling_auto_rolling_schedules_tick() {
        // Given
        let cv = makeAttachedCarousel(isAutoRolling: false)
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)

        // When
        cv.ss.setPagingEnabled(SSCollectionViewPresenter.PagingConfiguration(isAutoRolling: true))

        // Then
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
    }

    func test_set_paging_enabled_without_auto_rolling_cancels_pending_tick() {
        // Given
        let cv = makeAttachedCarousel()
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)

        // When
        cv.ss.setPagingEnabled(SSCollectionViewPresenter.PagingConfiguration(isAutoRolling: false))

        // Then
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)
    }

    func test_ss_cancel_auto_rolling_cancels_pending_tick() {
        // Given
        let cv = makeAttachedCarousel()

        // When
        cv.ss.cancelAutoRolling()

        // Then
        XCTAssertFalse(cv.presenter?.isAutoRolling ?? true)
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)
    }

    func test_ss_run_auto_rolling_turns_on_and_schedules_tick() {
        // Given
        let cv = makeAttachedCarousel(isAutoRolling: false)

        // When
        cv.ss.runAutoRolling()

        // Then — the first move waits for the interval
        XCTAssertTrue(cv.presenter?.isAutoRolling ?? false)
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
        XCTAssertEqual(cv.contentOffset.x, 0)
    }

    func test_tick_after_auto_rolling_turned_off_does_not_scroll_or_reschedule() {
        // Given — a tick that was already due when auto-rolling was turned off
        let cv = makeAttachedCarousel()
        cv.presenter?.isAutoRolling = false

        // When
        cv.presenter?.autoRollingTick()

        // Then
        XCTAssertEqual(cv.contentOffset.x, 0)
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)
    }

    func test_changing_interval_while_running_reschedules() {
        // Given — running, but with no tick pending
        let cv = makeAttachedCarousel(interval: 3.0)
        cv.presenter?.cancelAutoRolling()
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)

        // When
        cv.presenter?.pagingTimeInterval = 5.0

        // Then
        XCTAssertEqual(cv.presenter?.pagingTimeInterval, 5.0)
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
    }

    // MARK: - Interval Validation

    func test_interval_below_minimum_is_raised_to_minimum() {
        // Given
        let cv = makeCarousel()

        // When
        cv.presenter?.pagingTimeInterval = 0.1

        // Then
        XCTAssertEqual(
            cv.presenter?.pagingTimeInterval,
            SSCollectionViewPresenter.minimumAutoRollingTimeInterval
        )
    }

    func test_normalized_interval_keeps_valid_values() {
        XCTAssertEqual(SSCollectionViewPresenter.normalizedAutoRollingTimeInterval(0.5), 0.5)
        XCTAssertEqual(SSCollectionViewPresenter.normalizedAutoRollingTimeInterval(4.0), 4.0)
    }

    // MARK: - Presenter Re-setup

    /// Sets up a new presenter on the same collection view, with auto-rolling
    /// and data, as a screen would when it reconfigures its carousel.
    private func setUpPresenterAgain(on cv: UICollectionView) {
        cv.ss.setupPresenter()
        cv.ss.setPagingEnabled(SSCollectionViewPresenter.PagingConfiguration(isAutoRolling: true))
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(5), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        cv.layoutIfNeeded()
        // Paging setup (which starts auto-rolling) runs on the next turn.
        drainMainQueue()
    }

    private func observerViewCount(in cv: UICollectionView) -> Int {
        cv.subviews.filter { $0 is CollectionViewObserverView }.count
    }

    func test_setting_up_presenter_again_keeps_single_observer_view() {
        // Given
        let cv = makeAttachedCarousel()
        XCTAssertEqual(observerViewCount(in: cv), 1)

        // When
        setUpPresenterAgain(on: cv)
        setUpPresenterAgain(on: cv)

        // Then
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
        XCTAssertEqual(observerViewCount(in: cv), 1)
    }

    func test_window_changes_reach_replacement_presenter() {
        // Given
        let cv = makeAttachedCarousel()
        setUpPresenterAgain(on: cv)
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)

        // When
        cv.removeFromSuperview()

        // Then
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)

        // When
        window?.addSubview(cv)

        // Then
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
    }

    func test_replaced_presenter_stops_auto_rolling() {
        // Given — the old presenter still has a pending tick
        let cv = makeAttachedCarousel()
        let oldPresenter = cv.presenter
        XCTAssertTrue(oldPresenter?.hasPendingAutoRollingTick ?? false)

        // When
        setUpPresenterAgain(on: cv)
        oldPresenter?.autoRollingTick()

        // Then — the old presenter neither scrolls nor reschedules
        XCTAssertEqual(oldPresenter?.autoRollingAvailability, .unavailable)
        XCTAssertFalse(oldPresenter?.hasPendingAutoRollingTick ?? true)
        XCTAssertEqual(cv.contentOffset.x, 0)
        oldPresenter?.cancelAutoRolling()
    }

    // MARK: - Unavailable Conditions

    func test_auto_rolling_is_not_scheduled_without_window() {
        // Given / When
        let cv = makeCarousel(isAutoRolling: true)
        cv.reloadData()

        // Then
        XCTAssertEqual(cv.presenter?.autoRollingAvailability, .unavailable)
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)
    }

    func test_leaving_window_cancels_and_returning_reschedules() {
        // Given
        let cv = makeAttachedCarousel()
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)

        // When
        cv.removeFromSuperview()

        // Then
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)

        // When
        window?.addSubview(cv)

        // Then
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
    }

    func test_auto_rolling_is_scheduled_once_attached_after_being_enabled() {
        // Given — enabled before the collection view is on screen
        let cv = makeCarousel(isAutoRolling: true)
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)

        // When
        attach(cv)

        // Then
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
    }

    func test_auto_rolling_is_not_scheduled_with_single_item() {
        // Given / When
        let cv = makeAttachedCarousel(itemCount: 1)

        // Then
        XCTAssertEqual(cv.presenter?.autoRollingAvailability, .unavailable)
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)
    }

    // MARK: - Deferred Conditions

    func test_availability_is_deferred_while_ancestor_presents_view_controller() {
        // Given — the carousel lives in a child of a navigation controller,
        // and the navigation controller presents a modal over it.
        let cv = makeCarousel(isAutoRolling: true)
        let content = UIViewController()
        let navigation = UINavigationController(rootViewController: content)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        self.window = window
        content.view.addSubview(cv)
        cv.reloadData()
        cv.layoutIfNeeded()
        XCTAssertEqual(cv.presenter?.autoRollingAvailability, .available)

        // When
        let modal = UIViewController()
        modal.modalPresentationStyle = .overFullScreen
        navigation.present(modal, animated: false)

        // Then — still in the window, but covered
        XCTAssertNotNil(cv.window)
        XCTAssertEqual(cv.presenter?.autoRollingAvailability, .deferred)
    }

    func test_availability_is_deferred_during_programmatic_scroll() {
        // Given
        let cv = makeAttachedCarousel()

        // When
        cv.presenter?.isProgrammaticScrollAnimating = true

        // Then
        XCTAssertEqual(cv.presenter?.autoRollingAvailability, .deferred)
    }

    func test_deferred_tick_reschedules_without_scrolling() {
        // Given
        let cv = makeAttachedCarousel()
        cv.presenter?.isProgrammaticScrollAnimating = true

        // When
        cv.presenter?.autoRollingTick()

        // Then
        XCTAssertEqual(cv.contentOffset.x, 0)
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
    }

    // MARK: - Programmatic Scroll Interplay

    func test_tick_marks_programmatic_scroll_so_manual_moves_are_queued() {
        // Given
        let cv = makeAttachedCarousel()

        // When
        cv.presenter?.autoRollingTick()
        cv.presenter?.moveToNextPage(animated: true)

        // Then
        XCTAssertTrue(cv.presenter?.isProgrammaticScrollAnimating ?? false)
        XCTAssertEqual(cv.presenter?.pendingPageOffset, 1)
    }

    func test_will_begin_dragging_resets_programmatic_state_and_cancels_tick() {
        // Given
        let cv = makeAttachedCarousel()
        cv.presenter?.isProgrammaticScrollAnimating = true
        cv.presenter?.pendingPageOffset = 2

        // When
        cv.presenter?.scrollViewWillBeginDragging(cv)

        // Then
        XCTAssertFalse(cv.presenter?.isProgrammaticScrollAnimating ?? true)
        XCTAssertEqual(cv.presenter?.pendingPageOffset, 0)
        XCTAssertFalse(cv.presenter?.hasPendingAutoRollingTick ?? true)
    }

    func test_did_end_scrolling_animation_reschedules_tick() {
        // Given
        let cv = makeAttachedCarousel()
        cv.presenter?.cancelAutoRolling()

        // When
        cv.presenter?.scrollViewDidEndScrollingAnimation(cv)

        // Then
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
    }

    // MARK: - Lost Animation Recovery

    func test_tick_schedules_fallback_while_scroll_animates() {
        // Given
        let cv = makeAttachedCarousel()

        // When
        cv.presenter?.autoRollingTick()

        // Then — a tick stays pending even if the animation never reports its end
        XCTAssertTrue(cv.presenter?.isProgrammaticScrollAnimating ?? false)
        XCTAssertTrue(cv.presenter?.hasPendingAutoRollingTick ?? false)
    }

    func test_stale_programmatic_scroll_does_not_block_auto_rolling() {
        // Given — a programmatic scroll whose end callback was lost
        let cv = makeAttachedCarousel()
        cv.presenter?.isProgrammaticScrollAnimating = true
        cv.presenter?.pendingPageOffset = 2
        cv.presenter?.programmaticScrollStartTime = CACurrentMediaTime()
            - SSCollectionViewPresenter.programmaticScrollStaleTimeout - 0.1

        // When
        cv.presenter?.autoRollingTick()

        // Then — the lost state was cleared and a new page move started
        XCTAssertEqual(cv.presenter?.pendingPageOffset, 0)
        let startTime = cv.presenter?.programmaticScrollStartTime ?? 0
        XCTAssertLessThan(CACurrentMediaTime() - startTime, 0.5)
    }

    func test_stale_programmatic_scroll_does_not_queue_manual_moves_forever() {
        // Given
        let cv = makeAttachedCarousel(isAutoRolling: false)
        cv.presenter?.isProgrammaticScrollAnimating = true
        cv.presenter?.programmaticScrollStartTime = CACurrentMediaTime()
            - SSCollectionViewPresenter.programmaticScrollStaleTimeout - 0.1

        // When
        cv.presenter?.moveToNextPage(animated: false)

        // Then — the move ran instead of being queued
        XCTAssertEqual(cv.presenter?.pendingPageOffset, 0)
        XCTAssertEqual(cv.contentOffset.x, 385, accuracy: 0.5)
    }
}
