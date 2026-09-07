//
//  CellInfoTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2024/06/11.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

@MainActor
final class CellInfoTests: XCTestCase {
    // MARK: - CellInfo Stores Data

    func test_cell_info_stores_content_data() throws {
        // Given
        let banner = TestBanner(id: "523", title: "Hello, World!")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))

        // Then
        XCTAssertTrue(cellInfo.binderType == TestBannerCell.self)
        let state = try XCTUnwrap(cellInfo.state as? TestBanner)
        XCTAssertEqual(state.id, "523")
        XCTAssertEqual(state.title, "Hello, World!")
    }

    func test_cell_info_item_size() {
        // Given
        let banner = TestBanner(id: "644", title: "Hello, SSCollectionViewPresenter!")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))

        // When
        let size = cellInfo.size(constrainedTo: CGSize(width: 375, height: 200))

        // Then
        XCTAssertEqual(size, CGSize(width: 375, height: 100))
    }

    func test_cell_info_hashable() {
        // Given
        let banner = TestBanner(id: "777", title: "Hello, Swift!")
        let cellInfo1 = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))
        let cellInfo2 = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))

        // Then
        XCTAssertNotEqual(cellInfo1, cellInfo2, "Each CellInfo should have a unique UUID")
        XCTAssertEqual(cellInfo1, cellInfo1, "Same instance should be equal")
    }

    // MARK: - CellInfo Apply / Interaction

    func test_cell_info_apply_binds_data_to_correct_binder() {
        // Given
        let banner = TestBanner(id: "211", title: "ApplyTestItem")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))
        let cell = TestBannerCell()

        // When
        cellInfo.apply(to: cell)

        // Then
        XCTAssertEqual(cell.titleLabel.text, "ApplyTestItem")
    }

    func test_cell_info_should_methods_forward_cell_decision() {
        // Given
        let banner = TestBanner(id: "444", title: "TestItem")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, RejectingBannerCell>(state: banner))
        let cell = RejectingBannerCell()

        // When
        let shouldHighlight = cellInfo.shouldHighlight(to: cell)
        let shouldSelect = cellInfo.shouldSelect(to: cell)
        let shouldDeselect = cellInfo.shouldDeselect(to: cell)

        // Then
        XCTAssertFalse(shouldHighlight)
        XCTAssertFalse(shouldSelect)
        XCTAssertFalse(shouldDeselect)
    }

    func test_cell_info_should_methods_return_true_for_mismatched_binder() {
        // Given — the store's binder rejects, but a different cell type is passed
        let banner = TestBanner(id: "500", title: "TestItem")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, RejectingBannerCell>(state: banner))
        let otherCell = TestBannerCell()

        // When
        let shouldHighlight = cellInfo.shouldHighlight(to: otherCell)
        let shouldSelect = cellInfo.shouldSelect(to: otherCell)
        let shouldDeselect = cellInfo.shouldDeselect(to: otherCell)

        // Then
        XCTAssertTrue(shouldHighlight)
        XCTAssertTrue(shouldSelect)
        XCTAssertTrue(shouldDeselect)
    }

    func test_cell_info_did_select_calls_cell_method() {
        // Given
        let banner = TestBanner(id: "423", title: "TestItem")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))
        let cell = TestBannerCell()

        // When
        cellInfo.didSelect(to: cell)

        // Then
        XCTAssertTrue(cell.didSelectCalled)
        XCTAssertTrue(cellInfo.isSelected)
    }

    func test_cell_info_did_deselect_calls_cell_method() {
        // Given
        let banner = TestBanner(id: "909", title: "TestItem")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))
        let cell = TestBannerCell()
        cellInfo.didSelect(to: cell)

        // When
        cellInfo.didDeselect(to: cell)

        // Then
        XCTAssertTrue(cell.didDeselectCalled)
        XCTAssertFalse(cellInfo.isSelected)
    }

    func test_cell_info_did_highlight_calls_cell_method() {
        // Given
        let banner = TestBanner(id: "159", title: "TestItem")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))
        let cell = TestBannerCell()

        // When
        cellInfo.didHighlight(to: cell)

        // Then
        XCTAssertTrue(cell.didHighlightCalled)
        XCTAssertTrue(cellInfo.isHighlighted)
    }

    func test_cell_info_did_unhighlight_calls_cell_method() {
        // Given
        let banner = TestBanner(id: "951", title: "TestItem")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))
        let cell = TestBannerCell()
        cellInfo.didHighlight(to: cell)

        // When
        cellInfo.didUnhighlight(to: cell)

        // Then
        XCTAssertTrue(cell.didUnhighlightCalled)
        XCTAssertFalse(cellInfo.isHighlighted)
    }

    func test_cell_info_will_display_calls_cell_method() {
        // Given
        let banner = TestBanner(id: "523", title: "Item")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))
        let cell = TestBannerCell()

        // When
        cellInfo.willDisplay(to: cell)

        // Then
        XCTAssertTrue(cell.willDisplayCalled)
    }

    func test_cell_info_did_end_displaying_calls_cell_method() {
        // Given
        let banner = TestBanner(id: "699", title: "Hello, Swift!")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))
        let cell = TestBannerCell()

        // When
        cellInfo.didEndDisplaying(to: cell)

        // Then
        XCTAssertTrue(cell.didEndDisplayingCalled)
    }

    // MARK: - CellInfo Action Closure

    func test_cell_info_action_closure_initially_nil() {
        // Given
        let banner = TestBanner(id: "777", title: "TestItem")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))

        // Then
        XCTAssertNil(cellInfo.actionClosure)
    }

    // MARK: - CellInfo Selection State

    func test_cell_info_initial_selection_state() {
        // Given
        let banner = TestBanner(id: "909", title: "TestItem")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))

        // Then
        XCTAssertFalse(cellInfo.isSelected)
        XCTAssertFalse(cellInfo.isHighlighted)
    }

    // MARK: - CellInfo Index Title

    func test_cell_info_index_title_initial_value() {
        // Given
        let banner = TestBanner(id: "119", title: "TestItem")
        let cellInfo = SSCollectionViewModel.CellInfo(BindingStore<TestBanner, TestBannerCell>(state: banner))

        // Then
        XCTAssertNil(cellInfo.indexTitle, "indexTitle should be nil by default")
    }

    // MARK: - UICollectionViewCell.indexPath

    func test_cell_index_path_returns_nil_when_not_in_collection_view() {
        // Given
        let cell = TestBannerCell()

        // Then
        XCTAssertNil(cell.indexPath, "indexPath should be nil when cell is not in a collection view")
    }

    func test_cell_index_path_returns_correct_index_path_when_visible() {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners(10)
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(banners, cellType: TestBannerCell.self) }
        }
        cv.reloadData()
        cv.layoutIfNeeded()

        let expectedIndexPath = IndexPath(item: 3, section: 0)

        // When
        guard let cell = cv.cellForItem(at: expectedIndexPath) as? TestBannerCell else {
            XCTFail("Could not get cell at index path")
            return
        }
        let cellIndexPath = cell.indexPath

        // Then
        XCTAssertEqual(cellIndexPath, expectedIndexPath)
    }
}
