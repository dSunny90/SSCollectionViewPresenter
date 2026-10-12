//
//  FlowLayoutTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2024/06/11.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

@MainActor
final class FlowLayoutTests: XCTestCase {
    // MARK: - Size For Item

    func test_flow_layout_size_for_item() {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners(11)
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(banners, cellType: TestBannerCell.self) }
        }
        cv.reloadData()

        // When
        let layout = cv.collectionViewLayout
        let indexPath = IndexPath(item: 0, section: 0)
        let size = cv.presenter?.collectionView(cv, layout: layout, sizeForItemAt: indexPath)

        // Then
        XCTAssertEqual(size, CGSize(width: 375, height: 100))
    }

    // MARK: - Section Insets

    func test_flow_layout_section_insets() {
        // Given
        let cv = makeCollectionView()
        let cellInfos = makeCellInfos(from: makeSampleBanners(11))
        var section = SSCollectionViewModel.SectionInfo(items: cellInfos)
        section.sectionInset = UIEdgeInsets(top: 11, left: 10, bottom: 19, right: 30)
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [section]))
        cv.reloadData()

        // When
        let layout = cv.collectionViewLayout
        let inset = cv.presenter?.collectionView(cv, layout: layout, insetForSectionAt: 0)

        // Then
        XCTAssertEqual(inset, UIEdgeInsets(top: 11, left: 10, bottom: 19, right: 30))
    }

    // MARK: - Minimum Line Spacing

    func test_flow_layout_minimum_line_spacing() {
        // Given
        let cv = makeCollectionView()
        let cellInfos = makeCellInfos(from: makeSampleBanners())
        var section = SSCollectionViewModel.SectionInfo(items: cellInfos)
        section.minimumLineSpacing = 21
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [section]))
        cv.reloadData()

        // When
        let layout = cv.collectionViewLayout
        let spacing = cv.presenter?.collectionView(cv, layout: layout, minimumLineSpacingForSectionAt: 0)

        // Then
        XCTAssertEqual(spacing, 21)
    }

    // MARK: - Minimum Interitem Spacing

    func test_flow_layout_minimum_interitem_spacing() {
        // Given
        let cv = makeCollectionView()
        let cellInfos = makeCellInfos(from: makeSampleBanners(11))
        var section = SSCollectionViewModel.SectionInfo(items: cellInfos)
        section.minimumInteritemSpacing = 30
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [section]))
        cv.reloadData()

        // When
        let layout = cv.collectionViewLayout
        let spacing = cv.presenter?.collectionView(cv, layout: layout, minimumInteritemSpacingForSectionAt: 0)

        // Then
        XCTAssertEqual(spacing, 30)
    }

    // MARK: - Header / Footer Size

    func test_flow_layout_header_size() {
        // Given
        let cv = makeCollectionView()
        var section = SSCollectionViewModel.SectionInfo(items: makeCellInfos(from: makeSampleBanners(11)))
        section.setHeaderInfo(TestHeaderData(title: "Header"), viewType: TestHeaderView.self)
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [section]))
        cv.reloadData()

        // When
        let layout = cv.collectionViewLayout
        let size = cv.presenter?.collectionView(cv, layout: layout, referenceSizeForHeaderInSection: 0)

        // Then
        XCTAssertEqual(size, CGSize(width: 375, height: 50))
    }

    func test_flow_layout_footer_size() {
        // Given
        let cv = makeCollectionView()
        var section = SSCollectionViewModel.SectionInfo(items: makeCellInfos(from: makeSampleBanners(11)))
        section.setFooterInfo(TestFooterData(text: "Footer"), viewType: TestFooterView.self)
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [section]))
        cv.reloadData()

        // When
        let layout = cv.collectionViewLayout
        let size = cv.presenter?.collectionView(cv, layout: layout, referenceSizeForFooterInSection: 0)

        // Then
        XCTAssertEqual(size, CGSize(width: 375, height: 30))
    }

    // MARK: - Fallback Paths (nil ViewModel)

    func test_size_for_item_with_nil_view_model_returns_flow_layout_default() throws {
        // Given
        let cv = makeCollectionView()
        let flowLayout = try XCTUnwrap(cv.collectionViewLayout as? UICollectionViewFlowLayout)
        flowLayout.itemSize = CGSize(width: 119, height: 59)

        // When
        let size = cv.presenter?.collectionView(cv, layout: flowLayout, sizeForItemAt: IndexPath(item: 0, section: 0))

        // Then
        XCTAssertEqual(size, CGSize(width: 119, height: 59))
    }

    func test_size_for_item_with_non_flow_layout_returns_zero() {
        // Given
        let cv = makeCollectionView()
        let nonFlowLayout = UICollectionViewLayout()

        // When
        let size = cv.presenter?.collectionView(cv, layout: nonFlowLayout, sizeForItemAt: IndexPath(item: 0, section: 0))

        // Then
        XCTAssertEqual(size, .zero)
    }

    func test_inset_for_section_with_nil_view_model_returns_flow_layout_default() throws {
        // Given
        let cv = makeCollectionView()
        let flowLayout = try XCTUnwrap(cv.collectionViewLayout as? UICollectionViewFlowLayout)
        flowLayout.sectionInset = UIEdgeInsets(top: 23, left: 29, bottom: 31, right: 37)

        // When
        let inset = cv.presenter?.collectionView(cv, layout: flowLayout, insetForSectionAt: 0)

        // Then
        XCTAssertEqual(inset, UIEdgeInsets(top: 23, left: 29, bottom: 31, right: 37))
    }

    func test_minimum_line_spacing_with_nil_view_model_returns_flow_layout_default() throws {
        // Given
        let cv = makeCollectionView()
        let flowLayout = try XCTUnwrap(cv.collectionViewLayout as? UICollectionViewFlowLayout)
        flowLayout.minimumLineSpacing = 41

        // When
        let spacing = cv.presenter?.collectionView(cv, layout: flowLayout, minimumLineSpacingForSectionAt: 0)

        // Then
        XCTAssertEqual(spacing, 41)
    }

    func test_header_size_with_nil_view_model_returns_flow_layout_default() throws {
        // Given
        let cv = makeCollectionView()
        let flowLayout = try XCTUnwrap(cv.collectionViewLayout as? UICollectionViewFlowLayout)
        flowLayout.headerReferenceSize = CGSize(width: 375, height: 60)

        // When
        let size = cv.presenter?.collectionView(cv, layout: flowLayout, referenceSizeForHeaderInSection: 0)

        // Then
        XCTAssertEqual(size, CGSize(width: 375, height: 60))
    }

    func test_footer_size_with_non_flow_layout_returns_zero() {
        // Given
        let cv = makeCollectionView()
        let nonFlowLayout = UICollectionViewLayout()

        // When
        let size = cv.presenter?.collectionView(cv, layout: nonFlowLayout, referenceSizeForFooterInSection: 0)

        // Then
        XCTAssertEqual(size, .zero)
    }

    // MARK: - Section Insets Nil Fallback

    func test_section_insets_nil_falls_back_to_flow_layout_default() throws {
        // Given
        let cv = makeCollectionView()
        let cellInfos = makeCellInfos(from: makeSampleBanners(3))
        let section = SSCollectionViewModel.SectionInfo(items: cellInfos)
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [section]))
        cv.reloadData()

        let flowLayout = try XCTUnwrap(cv.collectionViewLayout as? UICollectionViewFlowLayout)
        flowLayout.sectionInset = UIEdgeInsets(top: 5, left: 5, bottom: 5, right: 5)

        // When — section has no custom insets
        let inset = cv.presenter?.collectionView(cv, layout: flowLayout, insetForSectionAt: 0)

        // Then
        XCTAssertEqual(inset, UIEdgeInsets(top: 5, left: 5, bottom: 5, right: 5))
    }

    // MARK: - Non-Flow Layout Fallbacks

    func test_spacing_and_inset_with_non_flow_layout_return_zero() {
        // Given
        let cv = makeCollectionView()
        let nonFlowLayout = UICollectionViewLayout()

        // When
        let inset = cv.presenter?.collectionView(cv, layout: nonFlowLayout, insetForSectionAt: 0)
        let lineSpacing = cv.presenter?.collectionView(cv, layout: nonFlowLayout, minimumLineSpacingForSectionAt: 0)
        let itemSpacing = cv.presenter?.collectionView(cv, layout: nonFlowLayout, minimumInteritemSpacingForSectionAt: 0)
        let headerSize = cv.presenter?.collectionView(cv, layout: nonFlowLayout, referenceSizeForHeaderInSection: 0)

        // Then
        XCTAssertEqual(inset, .zero)
        XCTAssertEqual(lineSpacing, 0)
        XCTAssertEqual(itemSpacing, 0)
        XCTAssertEqual(headerSize, .zero)
    }

    func test_interitem_spacing_and_footer_size_with_nil_view_model_return_flow_layout_default() throws {
        // Given
        let cv = makeCollectionView()
        let flowLayout = try XCTUnwrap(cv.collectionViewLayout as? UICollectionViewFlowLayout)
        flowLayout.minimumInteritemSpacing = 13
        flowLayout.footerReferenceSize = CGSize(width: 375, height: 17)

        // When
        let itemSpacing = cv.presenter?.collectionView(cv, layout: flowLayout, minimumInteritemSpacingForSectionAt: 0)
        let footerSize = cv.presenter?.collectionView(cv, layout: flowLayout, referenceSizeForFooterInSection: 0)

        // Then
        XCTAssertEqual(itemSpacing, 13)
        XCTAssertEqual(footerSize, CGSize(width: 375, height: 17))
    }

    // MARK: - Grid (gridColumnCount > 0)

    func test_grid_vertical_columns_split_width() throws {
        // Given — 375pt wide: (375 - left 10 - right 20 - 2 * spacing 7.5) / 3 = 110
        let cv = makeGridCollectionView(
            direction: .vertical,
            gridColumns: 3,
            inset: UIEdgeInsets(top: 0, left: 10, bottom: 0, right: 20),
            interitemSpacing: 7.5,
            itemCount: 6
        )

        // When
        let size = cv.presenter?.collectionView(cv, layout: cv.collectionViewLayout, sizeForItemAt: IndexPath(item: 0, section: 0))
        attachToWindow(cv)
        let attrs = sortedCellAttributes(cv)

        // Then — width derived from the grid, height from the cell
        XCTAssertEqual(size, CGSize(width: 110, height: 100))
        XCTAssertEqual(attrs.count, 6)
        let first = try XCTUnwrap(attrs.first)
        XCTAssertEqual(first.frame.minX, 10, accuracy: 0.5)
        XCTAssertEqual(attrs[2].frame.minY, first.frame.minY, accuracy: 0.5, "3 items share the first row")
        XCTAssertGreaterThan(attrs[3].frame.minY, first.frame.minY, "4th item wraps to the second row")
    }

    func test_grid_keeps_column_count_at_any_width() {
        // Given — widths such as 382 used to push the third item to the next row
        for columns in [3, 6, 7] {
            for width in stride(from: CGFloat(370), through: 510, by: 1) {
                let cv = makeGridCollectionView(
                    frame: CGRect(x: 0, y: 0, width: width, height: 500),
                    direction: .vertical,
                    gridColumns: columns,
                    interitemSpacing: 10,
                    itemCount: columns + 1
                )

                // When
                cv.layoutIfNeeded()
                let attrs = sortedCellAttributes(cv)

                // Then
                XCTAssertEqual(
                    attrs.filter { $0.frame.minY == attrs.first?.frame.minY }.count,
                    columns,
                    "\(columns) columns, width \(width)"
                )
            }
        }
    }

    func test_grid_horizontal_columns_split_height() throws {
        // Given — 667pt tall: (667 - top 10 - bottom 20 - 2 * spacing 5) / 3 = 209
        let cv = makeGridCollectionView(
            direction: .horizontal,
            gridColumns: 3,
            inset: UIEdgeInsets(top: 10, left: 0, bottom: 20, right: 0),
            interitemSpacing: 5,
            itemCount: 6
        )

        // When
        let size = cv.presenter?.collectionView(cv, layout: cv.collectionViewLayout, sizeForItemAt: IndexPath(item: 0, section: 0))
        attachToWindow(cv)
        let attrs = sortedCellAttributes(cv)

        // Then — height derived from the grid (rows), width from the cell
        XCTAssertEqual(size, CGSize(width: 375, height: 209))
        XCTAssertEqual(attrs.count, 6)
        let first = try XCTUnwrap(attrs.first)
        XCTAssertEqual(first.frame.minY, 10, accuracy: 0.5)
        XCTAssertEqual(attrs[1].frame.minY, first.frame.maxY + 5, accuracy: 0.5, "Items stack top-to-bottom within a column")
        XCTAssertEqual(attrs[2].frame.minX, first.frame.minX, accuracy: 0.5, "3 items share the first column")
        XCTAssertGreaterThan(attrs[3].frame.minX, first.frame.minX, "4th item wraps to the next column")
    }

    func test_grid_with_nil_cell_size_falls_back_to_flow_layout_item_size() throws {
        // gridColumnCount 1 and 0 both give a full-width (vertical) / full-height (horizontal) item
        for gridColumns in [1, 0] {
            // Given — a cell that returns no size, in vertical and horizontal grids
            let vertical = makeCollectionView()
            let horizontal = makeCollectionView()
            for cv in [vertical, horizontal] {
                let flowLayout = try XCTUnwrap(cv.collectionViewLayout as? UICollectionViewFlowLayout)
                flowLayout.itemSize = CGSize(width: 77, height: 33)
                flowLayout.scrollDirection = cv === horizontal ? .horizontal : .vertical
                _ = cv.ss.buildViewModel { builder in
                    builder.section {
                        builder.gridColumnCount(gridColumns)
                        builder.sectionInset(.zero)
                        builder.cells(makeSampleBanners(1), cellType: UnsizedBannerCell.self)
                    }
                }
            }

            // When
            let verticalSize = vertical.presenter?.collectionView(
                vertical, layout: vertical.collectionViewLayout, sizeForItemAt: IndexPath(item: 0, section: 0)
            )
            let horizontalSize = horizontal.presenter?.collectionView(
                horizontal, layout: horizontal.collectionViewLayout, sizeForItemAt: IndexPath(item: 0, section: 0)
            )

            // Then — the grid dimension is computed, the other comes from flowLayout.itemSize
            XCTAssertEqual(verticalSize, CGSize(width: 375, height: 33), "gridColumnCount \(gridColumns)")
            XCTAssertEqual(horizontalSize, CGSize(width: 77, height: 667), "gridColumnCount \(gridColumns)")
        }
    }

    func test_grid_with_non_flow_layout_uses_vertical_columns_and_zero_defaults() {
        // Given — no section inset / spacing, and a layout that is not a flow layout
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.gridColumnCount(2)
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
        }

        // When
        let size = cv.presenter?.collectionView(cv, layout: UICollectionViewLayout(), sizeForItemAt: IndexPath(item: 0, section: 0))

        // Then — columns split the width with zero inset / spacing; height from the cell
        XCTAssertEqual(size, CGSize(width: 187.5, height: 100))
    }

    // MARK: - Grid (gridColumnCount == 0)

    func test_grid_zero_columns_vertical_uses_full_width() {
        // Given — 320pt wide, so the cell's own 375pt width would not match
        let cv = makeGridCollectionView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 500),
            direction: .vertical,
            gridColumns: 0
        )

        // When
        let size = cv.presenter?.collectionView(cv, layout: cv.collectionViewLayout, sizeForItemAt: IndexPath(item: 0, section: 0))

        // Then — full collection view width, cell-provided height
        XCTAssertEqual(size, CGSize(width: 320, height: 100))
    }

    func test_grid_zero_columns_horizontal_uses_full_height() {
        // Given — 500pt tall, so the cell's own 100pt height would not match
        let cv = makeGridCollectionView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 500),
            direction: .horizontal,
            gridColumns: 0
        )

        // When
        let size = cv.presenter?.collectionView(cv, layout: cv.collectionViewLayout, sizeForItemAt: IndexPath(item: 0, section: 0))

        // Then — cell-provided width, full collection view height
        XCTAssertEqual(size, CGSize(width: 375, height: 500))
    }

    func test_grid_zero_columns_vertical_inset_keeps_top_and_bottom_only() {
        // Given
        let cv = makeGridCollectionView(
            direction: .vertical,
            gridColumns: 0,
            inset: UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
        )

        // When
        let inset = cv.presenter?.collectionView(cv, layout: cv.collectionViewLayout, insetForSectionAt: 0)

        // Then — horizontal insets are dropped so the item spans the full width
        XCTAssertEqual(inset, UIEdgeInsets(top: 1, left: 0, bottom: 3, right: 0))
    }

    func test_grid_zero_columns_horizontal_inset_keeps_left_and_right_only() {
        // Given
        let cv = makeGridCollectionView(
            direction: .horizontal,
            gridColumns: 0,
            inset: UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
        )

        // When
        let inset = cv.presenter?.collectionView(cv, layout: cv.collectionViewLayout, insetForSectionAt: 0)

        // Then — vertical insets are dropped so the item spans the full height
        XCTAssertEqual(inset, UIEdgeInsets(top: 0, left: 2, bottom: 0, right: 4))
    }

    // MARK: - UICollectionReusableView.sectionIndex

    func test_section_index_returns_section_of_visible_header_and_footer() throws {
        // Given — 2 sections, each with header (50) + 2 cells (200) + footer (30): all on screen
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel { builder in
            for index in 0..<2 {
                builder.section {
                    builder.header(TestHeaderData(title: "Header \(index)"), viewType: TestHeaderView.self)
                    builder.footer(TestFooterData(text: "Footer \(index)"), viewType: TestFooterView.self)
                    builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
                }
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        // When
        let header1 = try XCTUnwrap(cv.supplementaryView(
            forElementKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: 1)
        ))
        let footer0 = try XCTUnwrap(cv.supplementaryView(
            forElementKind: UICollectionView.elementKindSectionFooter, at: IndexPath(item: 0, section: 0)
        ))
        let footer1 = try XCTUnwrap(cv.supplementaryView(
            forElementKind: UICollectionView.elementKindSectionFooter, at: IndexPath(item: 0, section: 1)
        ))

        // Then
        XCTAssertEqual(header1.sectionIndex, 1)
        XCTAssertEqual(footer0.sectionIndex, 0)
        XCTAssertEqual(footer1.sectionIndex, 1)
    }

    func test_section_index_is_nil_for_view_outside_a_collection_view() {
        // Given
        let header = TestHeaderView(frame: CGRect(x: 0, y: 0, width: 375, height: 50))

        // Then
        XCTAssertNil(header.sectionIndex)
    }

    func test_section_index_is_nil_for_view_that_is_not_a_visible_supplementary_view() {
        // Given — a reusable view added as a plain subview of a collection view
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.header(TestHeaderData(title: "Header"), viewType: TestHeaderView.self)
                builder.cells(makeSampleBanners(1), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)
        let stray = TestHeaderView(frame: CGRect(x: 0, y: 0, width: 375, height: 50))
        cv.addSubview(stray)

        // Then — the collection view is found, but no visible supplementary view matches
        XCTAssertNil(stray.sectionIndex)
    }

    // MARK: - Helpers

    private func makeGridCollectionView(
        frame: CGRect = CGRect(x: 0, y: 0, width: 375, height: 667),
        direction: UICollectionView.ScrollDirection,
        gridColumns: Int,
        inset: UIEdgeInsets = .zero,
        interitemSpacing: CGFloat = 0,
        itemCount: Int = 1
    ) -> UICollectionView {
        let cv = makeCollectionView(frame: frame)
        (cv.collectionViewLayout as? UICollectionViewFlowLayout)?.scrollDirection = direction
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.gridColumnCount(gridColumns)
                builder.sectionInset(inset)
                builder.minimumInteritemSpacing(interitemSpacing)
                builder.minimumLineSpacing(0)
                builder.cells(makeSampleBanners(itemCount), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        return cv
    }
}

// MARK: - Test Doubles

/// A banner cell that provides no size, so the presenter falls back to the
/// flow layout's `itemSize`.
private final class UnsizedBannerCell: UICollectionViewCell, SSCollectionViewCellProtocol {
    static func size(with input: TestBanner?, constrainedTo parentSize: CGSize?) -> CGSize? { nil }

    var configurer: (UnsizedBannerCell, TestBanner) -> Void {
        { _, _ in }
    }
}
