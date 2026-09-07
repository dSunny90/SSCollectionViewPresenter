//
//  CellLifecycleTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2024/06/11.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

@MainActor
final class CellLifecycleTests: XCTestCase {
    // MARK: - willDisplay / didEndDisplaying (Cell)

    func test_will_display_cell_calls_lifecycle_method() {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners()
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(banners, cellType: TestBannerCell.self) }
        }
        cv.reloadData()
        cv.layoutIfNeeded()

        let cell = TestBannerCell()
        let indexPath = IndexPath(item: 0, section: 0)

        // When
        cv.presenter?.collectionView(cv, willDisplay: cell, forItemAt: indexPath)

        // Then
        XCTAssertTrue(cell.willDisplayCalled)
    }

    func test_will_display_cell_with_nil_view_model_is_no_op() {
        // Given
        let cv = makeCollectionView()
        let cell = TestBannerCell()

        // When — no viewModel set, should not crash
        cv.presenter?.collectionView(cv, willDisplay: cell, forItemAt: IndexPath(item: 0, section: 0))

        // Then
        XCTAssertFalse(cell.willDisplayCalled)
    }

    func test_did_end_displaying_cell_calls_lifecycle_method() {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners()
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(banners, cellType: TestBannerCell.self) }
        }
        cv.reloadData()

        let cell = TestBannerCell()
        let indexPath = IndexPath(item: 1, section: 0)

        // When
        cv.presenter?.collectionView(cv, didEndDisplaying: cell, forItemAt: indexPath)

        // Then
        XCTAssertTrue(cell.didEndDisplayingCalled)
    }

    // MARK: - willDisplay / didEndDisplaying (Supplementary)

    func test_will_display_supplementary_view_header() {
        // Given
        let cv = makeCollectionView()
        var section = SSCollectionViewModel.SectionInfo(items: makeCellInfos(from: makeSampleBanners(3)))
        section.setHeaderInfo(TestHeaderData(title: "Header"), viewType: TestHeaderView.self)
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [section]))
        cv.reloadData()

        let headerView = TestHeaderView()
        let indexPath = IndexPath(item: 0, section: 0)

        // When
        cv.presenter?.collectionView(
            cv, willDisplaySupplementaryView: headerView,
            forElementKind: UICollectionView.elementKindSectionHeader, at: indexPath
        )

        // Then
        XCTAssertTrue(headerView.willDisplayCalled)
    }

    func test_will_display_supplementary_view_footer() {
        // Given
        let cv = makeCollectionView()
        var section = SSCollectionViewModel.SectionInfo(items: makeCellInfos(from: makeSampleBanners(3)))
        section.setFooterInfo(TestFooterData(text: "Footer"), viewType: TestFooterView.self)
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [section]))
        cv.reloadData()

        let footerView = TestFooterView()
        let indexPath = IndexPath(item: 0, section: 0)

        // When
        cv.presenter?.collectionView(
            cv, willDisplaySupplementaryView: footerView,
            forElementKind: UICollectionView.elementKindSectionFooter, at: indexPath
        )

        // Then
        XCTAssertTrue(footerView.willDisplayCalled)
    }

    func test_did_end_displaying_supplementary_view_header() {
        // Given
        let cv = makeCollectionView()
        var section = SSCollectionViewModel.SectionInfo(items: makeCellInfos(from: makeSampleBanners(3)))
        section.setHeaderInfo(TestHeaderData(title: "Header"), viewType: TestHeaderView.self)
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [section]))
        cv.reloadData()

        let headerView = TestHeaderView()
        let indexPath = IndexPath(item: 0, section: 0)

        // When
        cv.presenter?.collectionView(
            cv, didEndDisplayingSupplementaryView: headerView,
            forElementOfKind: UICollectionView.elementKindSectionHeader, at: indexPath
        )

        // Then
        XCTAssertTrue(headerView.didEndDisplayingCalled)
    }

    func test_did_end_displaying_supplementary_view_footer() {
        // Given
        let cv = makeCollectionView()
        var section = SSCollectionViewModel.SectionInfo(items: makeCellInfos(from: makeSampleBanners(3)))
        section.setFooterInfo(TestFooterData(text: "Footer"), viewType: TestFooterView.self)
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [section]))
        cv.reloadData()

        let footerView = TestFooterView()
        let indexPath = IndexPath(item: 0, section: 0)

        // When
        cv.presenter?.collectionView(
            cv, didEndDisplayingSupplementaryView: footerView,
            forElementOfKind: UICollectionView.elementKindSectionFooter, at: indexPath
        )

        // Then
        XCTAssertTrue(footerView.didEndDisplayingCalled)
    }

    func test_will_display_supplementary_view_unknown_kind_is_no_op() {
        // Given
        let cv = makeCollectionView()
        var section = SSCollectionViewModel.SectionInfo(items: makeCellInfos(from: makeSampleBanners(3)))
        section.setHeaderInfo(TestHeaderData(title: "Header"), viewType: TestHeaderView.self)
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [section]))

        let headerView = TestHeaderView()

        // When — unknown element kind should be a no-op
        cv.presenter?.collectionView(
            cv, willDisplaySupplementaryView: headerView,
            forElementKind: "UnknownKind", at: IndexPath(item: 0, section: 0)
        )

        // Then
        XCTAssertFalse(headerView.willDisplayCalled)
    }

    // MARK: - Infinite Page Lifecycle

    func test_will_display_cell_with_infinite_page_middle_range() {
        // Given
        let cv = makeCollectionView()
        cv.ss.setPagingEnabled(SSCollectionViewPresenter.PagingConfiguration(isInfinitePage: true))
        let banners = makeSampleBanners(5)
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(banners, cellType: TestBannerCell.self) }
        }
        cv.reloadData()

        let cell = TestBannerCell()
        let indexPath = IndexPath(item: 7, section: 0)

        // When
        cv.presenter?.collectionView(cv, willDisplay: cell, forItemAt: indexPath)

        // Then
        XCTAssertTrue(cell.willDisplayCalled)
    }

    func test_did_end_displaying_cell_with_infinite_page() {
        // Given
        let cv = makeCollectionView()
        cv.ss.setPagingEnabled(SSCollectionViewPresenter.PagingConfiguration(isInfinitePage: true))
        let banners = makeSampleBanners(5)
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(banners, cellType: TestBannerCell.self) }
        }
        cv.reloadData()

        let cell = TestBannerCell()
        let indexPath = IndexPath(item: 8, section: 0)

        // When
        cv.presenter?.collectionView(cv, didEndDisplaying: cell, forItemAt: indexPath)

        // Then
        XCTAssertTrue(cell.didEndDisplayingCalled)
    }

    // MARK: - Should Highlight / Select / Deselect

    func test_should_methods_forward_cell_decision() {
        // Given
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(makeSampleBanners(), cellType: RejectingBannerCell.self) }
        }
        cv.reloadData()
        cv.layoutIfNeeded()

        let indexPath = IndexPath(item: 0, section: 0)

        // When
        let shouldHighlight = cv.presenter?.collectionView(cv, shouldHighlightItemAt: indexPath)
        let shouldSelect = cv.presenter?.collectionView(cv, shouldSelectItemAt: indexPath)
        let shouldDeselect = cv.presenter?.collectionView(cv, shouldDeselectItemAt: indexPath)

        // Then
        XCTAssertEqual(shouldHighlight, false)
        XCTAssertEqual(shouldSelect, false)
        XCTAssertEqual(shouldDeselect, false)
    }

    func test_should_methods_return_true_when_cell_is_not_visible() {
        // Given — the item exists in the model, but its cell is off-screen
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(makeSampleBanners(20), cellType: RejectingBannerCell.self) }
        }
        cv.reloadData()
        cv.layoutIfNeeded()

        let offscreen = IndexPath(item: 15, section: 0)
        XCTAssertNil(cv.cellForItem(at: offscreen))

        // When
        let shouldHighlight = cv.presenter?.collectionView(cv, shouldHighlightItemAt: offscreen)
        let shouldSelect = cv.presenter?.collectionView(cv, shouldSelectItemAt: offscreen)
        let shouldDeselect = cv.presenter?.collectionView(cv, shouldDeselectItemAt: offscreen)

        // Then
        XCTAssertEqual(shouldHighlight, true)
        XCTAssertEqual(shouldSelect, true)
        XCTAssertEqual(shouldDeselect, true)
    }

    // MARK: - Highlight / Select

    func test_did_select_item_calls_cell_method() throws {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners()
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(banners, cellType: TestBannerCell.self) }
        }
        cv.reloadData()
        cv.layoutIfNeeded()

        let indexPath = IndexPath(item: 0, section: 0)

        // When
        let cell = try XCTUnwrap(cv.cellForItem(at: indexPath) as? TestBannerCell)
        cv.presenter?.collectionView(cv, didSelectItemAt: indexPath)

        // Then
        XCTAssertTrue(cell.didSelectCalled)
    }

    func test_did_deselect_item_calls_cell_method() throws {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners()
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(banners, cellType: TestBannerCell.self) }
        }
        cv.reloadData()
        cv.layoutIfNeeded()

        let indexPath = IndexPath(item: 0, section: 0)

        // When
        let cell = try XCTUnwrap(cv.cellForItem(at: indexPath) as? TestBannerCell)
        cv.presenter?.collectionView(cv, didDeselectItemAt: indexPath)

        // Then
        XCTAssertTrue(cell.didDeselectCalled)
    }

    func test_did_highlight_item_calls_cell_method() throws {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners()
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(banners, cellType: TestBannerCell.self) }
        }
        cv.reloadData()
        cv.layoutIfNeeded()

        let indexPath = IndexPath(item: 0, section: 0)

        // When
        let cell = try XCTUnwrap(cv.cellForItem(at: indexPath) as? TestBannerCell)
        cv.presenter?.collectionView(cv, didHighlightItemAt: indexPath)

        // Then
        XCTAssertTrue(cell.didHighlightCalled)
    }

    func test_did_unhighlight_item_calls_cell_method() throws {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners()
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(banners, cellType: TestBannerCell.self) }
        }
        cv.reloadData()
        cv.layoutIfNeeded()

        let indexPath = IndexPath(item: 0, section: 0)

        // When
        let cell = try XCTUnwrap(cv.cellForItem(at: indexPath) as? TestBannerCell)
        cv.presenter?.collectionView(cv, didUnhighlightItemAt: indexPath)

        // Then
        XCTAssertTrue(cell.didUnhighlightCalled)
    }

    // MARK: - Infinite Page Selection

    /// A horizontal one-page carousel of 3 items (9 displayed with infinite
    /// paging), scrolled to the middle copy of item 1 (displayed item 4).
    private func makeInfiniteCarouselShowingMiddleCopy() -> (UICollectionView, IndexPath) {
        let cv = makeCollectionView()
        (cv.collectionViewLayout as? UICollectionViewFlowLayout)?.scrollDirection = .horizontal
        cv.ss.setPagingEnabled(SSCollectionViewPresenter.PagingConfiguration(isInfinitePage: true))
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self) }
        }
        attachToWindow(cv)
        cv.frame = CGRect(x: 0, y: 0, width: 375, height: 100)
        cv.reloadData()
        cv.layoutIfNeeded()

        let displayed = IndexPath(item: 4, section: 0)
        cv.scrollToItem(at: displayed, at: .left, animated: false)
        cv.layoutIfNeeded()
        return (cv, displayed)
    }

    func test_did_select_with_infinite_page_forwards_to_displayed_cell() {
        // Given
        let (cv, displayed) = makeInfiniteCarouselShowingMiddleCopy()
        let cell = cv.cellForItem(at: displayed) as? TestBannerCell
        XCTAssertNotNil(cell)

        // When
        cv.presenter?.collectionView(cv, didSelectItemAt: displayed)

        // Then
        XCTAssertTrue(cell?.didSelectCalled ?? false)
    }

    func test_did_highlight_with_infinite_page_forwards_to_displayed_cell() {
        // Given
        let (cv, displayed) = makeInfiniteCarouselShowingMiddleCopy()
        let cell = cv.cellForItem(at: displayed) as? TestBannerCell
        XCTAssertNotNil(cell)

        // When
        cv.presenter?.collectionView(cv, didHighlightItemAt: displayed)

        // Then
        XCTAssertTrue(cell?.didHighlightCalled ?? false)
    }

    func test_primary_action_with_infinite_page_receives_model_index_path() throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("Requires iOS 16") }

        // Given
        let (cv, displayed) = makeInfiniteCarouselShowingMiddleCopy()
        var receivedIndexPath: IndexPath?
        cv.ss.onPerformPrimaryAction { indexPath, _ in
            receivedIndexPath = indexPath
            return nil
        }

        // When
        _ = cv.presenter?.collectionView(cv, canPerformPrimaryActionForItemAt: displayed)

        // Then
        XCTAssertEqual(receivedIndexPath, IndexPath(item: 1, section: 0))
    }

    // MARK: - Empty Section

    func test_cell_delegate_methods_with_empty_section_do_not_crash() {
        // Given — a section that had items is now empty, while UIKit still
        // reports the old index paths (e.g. didEndDisplaying after reload).
        let cv = makeCollectionView()
        let cell = TestBannerCell()
        let stale = IndexPath(item: 2, section: 0)
        let missingSection = IndexPath(item: 0, section: 2)

        // When — before any view model is set
        cv.presenter?.collectionView(cv, didSelectItemAt: stale)
        let shouldSelectWithoutViewModel = cv.presenter?.collectionView(cv, shouldSelectItemAt: stale)

        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [
            SSCollectionViewModel.SectionInfo(items: [])
        ]))

        // When — a section index beyond the view model
        cv.presenter?.collectionView(cv, didSelectItemAt: missingSection)
        let shouldSelectInMissingSection = cv.presenter?.collectionView(cv, shouldSelectItemAt: missingSection)

        // When — a stale item index in the empty section
        cv.presenter?.collectionView(cv, willDisplay: cell, forItemAt: stale)
        cv.presenter?.collectionView(cv, didEndDisplaying: cell, forItemAt: stale)
        let shouldHighlight = cv.presenter?.collectionView(cv, shouldHighlightItemAt: stale)
        cv.presenter?.collectionView(cv, didHighlightItemAt: stale)
        cv.presenter?.collectionView(cv, didUnhighlightItemAt: stale)
        let shouldSelect = cv.presenter?.collectionView(cv, shouldSelectItemAt: stale)
        let shouldDeselect = cv.presenter?.collectionView(cv, shouldDeselectItemAt: stale)
        cv.presenter?.collectionView(cv, didSelectItemAt: stale)
        cv.presenter?.collectionView(cv, didDeselectItemAt: stale)
        _ = cv.presenter?.collectionView(
            cv, layout: cv.collectionViewLayout, sizeForItemAt: stale
        )
        if #available(iOS 16.0, *) {
            cv.ss.onPerformPrimaryAction { _, _ in { } }
            XCTAssertEqual(
                cv.presenter?.collectionView(cv, canPerformPrimaryActionForItemAt: stale),
                false
            )
            cv.presenter?.collectionView(cv, performPrimaryActionForItemAt: stale)
        }

        // Then — no crash, and the defaults are returned
        XCTAssertFalse(cell.willDisplayCalled)
        XCTAssertFalse(cell.didEndDisplayingCalled)
        XCTAssertEqual(shouldHighlight, true)
        XCTAssertEqual(shouldSelect, true)
        XCTAssertEqual(shouldDeselect, true)
        XCTAssertEqual(shouldSelectWithoutViewModel, true)
        XCTAssertEqual(shouldSelectInMissingSection, true)
    }

    func test_cell_delegate_methods_with_empty_infinite_section_do_not_crash() {
        // Given
        let cv = makeCollectionView()
        cv.ss.setPagingEnabled(SSCollectionViewPresenter.PagingConfiguration(isInfinitePage: true))
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [
            SSCollectionViewModel.SectionInfo(items: [])
        ]))
        let cell = TestBannerCell()

        // When
        cv.presenter?.collectionView(cv, didEndDisplaying: cell, forItemAt: IndexPath(item: 4, section: 0))
        cv.presenter?.collectionView(cv, didSelectItemAt: IndexPath(item: 4, section: 0))

        // Then
        XCTAssertFalse(cell.didEndDisplayingCalled)
    }

    // MARK: - Index Resolution

    func test_resolve_cell_info_wraps_index_only_with_infinite_page() {
        // Given
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self) }
        }
        let beyondCount = IndexPath(item: 4, section: 0)

        // When / Then — without infinite paging, an out-of-range index is not wrapped
        XCTAssertNil(cv.presenter?.resolveCellInfo(at: beyondCount))

        // When / Then — with infinite paging, it maps back into the model range
        cv.ss.setPagingEnabled(.init(isInfinitePage: true))
        XCTAssertEqual(
            cv.presenter?.resolveCellInfo(at: beyondCount)?.modelIndexPath,
            IndexPath(item: 1, section: 0)
        )
    }
}
