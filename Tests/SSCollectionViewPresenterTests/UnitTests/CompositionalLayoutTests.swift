//
//  CompositionalLayoutTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2024/06/23.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

@MainActor
final class CompositionalLayoutTests: XCTestCase {
    // MARK: - Vertical Single Column: Full-Width Stacked

    @available(iOS 13.0, *)
    func test_vertical_single_column_cells_are_full_width_and_stacked() {
        // Given — single-column vertical, height 100
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .vertical,
                itemSize: .uniform(columns: 1, height: 100)
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        let attrs = sortedCellAttributes(cv)
        XCTAssertEqual(attrs.count, 3, "Should have 3 cells")

        for attr in attrs {
            // Then - Full container width
            XCTAssertEqual(attr.frame.width, 375, accuracy: 1)
            XCTAssertEqual(attr.frame.height, 100, accuracy: 1)
        }

        // Vertically stacked: each cell below the previous
        XCTAssertGreaterThanOrEqual(attrs[1].frame.origin.y, attrs[0].frame.maxY - 1)
        XCTAssertGreaterThanOrEqual(attrs[2].frame.origin.y, attrs[1].frame.maxY - 1)

        // Then - Content size: 3 * 100pt = 300pt
        XCTAssertEqual(cv.contentSize.height, 300, accuracy: 1)
        XCTAssertEqual(cv.contentSize.width, 375, accuracy: 1)
    }

    // MARK: - Horizontal Grid: Items Side-By-Side

    @available(iOS 13.0, *)
    func test_horizontal_2_column_grid_items_side_by_side() {
        // Given — horizontal 2-column grid: items placed left-to-right
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 2, height: 120)
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        let attrs = sortedCellAttributes(cv)
        // First group (items 0 & 1) should always be computed
        guard attrs.count >= 2 else {
            return XCTFail("At least first group of 2 cells should be laid out, got \(attrs.count)")
        }

        let expectedWidth = 375.0 / 2.0

        // Then - Each cell width should be half of container
        XCTAssertEqual(attrs[0].frame.width, expectedWidth, accuracy: 1)
        XCTAssertEqual(attrs[1].frame.width, expectedWidth, accuracy: 1)

        // Then - Height should match config
        XCTAssertEqual(attrs[0].frame.height, 120, accuracy: 1)
        XCTAssertEqual(attrs[1].frame.height, 120, accuracy: 1)

        // Then - Same row: same Y, left item then right item
        XCTAssertEqual(attrs[0].frame.origin.y, attrs[1].frame.origin.y, accuracy: 1)
        XCTAssertLessThan(attrs[0].frame.origin.x, attrs[1].frame.origin.x)

        // Then - Items should not overlap
        XCTAssertFalse(attrs[0].frame.intersects(attrs[1].frame))

        // Then - Content size: 4 items / 2 columns = 2 rows * 120pt = 240pt
        XCTAssertEqual(cv.contentSize.height, 240, accuracy: 1)
        XCTAssertEqual(cv.contentSize.width, 375, accuracy: 1)
    }

    @available(iOS 13.0, *)
    func test_horizontal_3_column_grid_items_arranged_left_to_right() {
        // Given — 3-column horizontal grid
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 3, height: 100)
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(6), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        let attrs = sortedCellAttributes(cv)
        guard attrs.count >= 3 else {
            return XCTFail("First group of 3 cells should exist, got \(attrs.count)")
        }

        let expectedWidth = 375.0 / 3.0

        // Then - Width ~1/3 of container
        for i in 0..<3 {
            XCTAssertEqual(attrs[i].frame.width, expectedWidth, accuracy: 1)
            XCTAssertEqual(attrs[i].frame.height, 100, accuracy: 1)
        }

        // Then - All 3 items at same Y
        XCTAssertEqual(attrs[0].frame.origin.y, attrs[1].frame.origin.y, accuracy: 1)
        XCTAssertEqual(attrs[1].frame.origin.y, attrs[2].frame.origin.y, accuracy: 1)

        // Then - X ordering: left to right
        XCTAssertLessThan(attrs[0].frame.origin.x, attrs[1].frame.origin.x)
        XCTAssertLessThan(attrs[1].frame.origin.x, attrs[2].frame.origin.x)

        // Then - Content size: 6 items / 3 columns = 2 rows * 100pt = 200pt
        XCTAssertEqual(cv.contentSize.height, 200, accuracy: 1)
    }

    // MARK: - Multi-Section with Different Configs

    @available(iOS 13.0, *)
    func test_vertical_columns_share_a_row() {
        // Given
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .vertical,
                itemSize: .uniform(columns: 3, height: 90)
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()

        // When
        attachToWindow(cv)
        let frames = sortedCellAttributes(cv).map(\.frame)

        // Then
        XCTAssertEqual(frames, [
            CGRect(x: 0, y: 0, width: 125, height: 90),
            CGRect(x: 125, y: 0, width: 125, height: 90),
            CGRect(x: 250, y: 0, width: 125, height: 90),
            CGRect(x: 0, y: 90, width: 125, height: 90)
        ])
    }

    @available(iOS 13.0, *)
    func test_fixed_width_is_kept_with_columns() {
        for direction in [UICollectionView.ScrollDirection.vertical, .horizontal] {
            for usesSectionInfo in [false, true] {
                // Given — spacing from the layout section or from the section info
                let cv = makeCompositionalCollectionView(
                    sections: [SSCompositionalLayoutSection(
                        direction: direction,
                        itemSize: .uniform(columns: 2, width: 100, height: 90),
                        itemSpacing: usesSectionInfo ? nil : 10
                    )]
                ) { builder in
                    builder.section {
                        if usesSectionInfo { builder.minimumInteritemSpacing(10) }
                        builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
                    }
                }

                // When
                let frames = sortedCellAttributes(cv).map(\.frame)

                // Then
                XCTAssertEqual(frames, [
                    CGRect(x: 0, y: 0, width: 100, height: 90),
                    CGRect(x: 110, y: 0, width: 100, height: 90),
                    CGRect(x: 0, y: 90, width: 100, height: 90)
                ], "direction \(direction.rawValue), section info \(usesSectionInfo)")
            }
        }
    }

    @available(iOS 13.0, *)
    func test_fixed_width_items_are_adjacent_when_scrolling_sideways() {
        // Given / When
        let cv = makeCompositionalCollectionView(
            sections: [SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(width: 100, height: 90),
                scrolling: .continuous,
                lineSpacing: 10
            )]
        ) { builder in
            builder.section { builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self) }
        }

        // Then
        XCTAssertEqual(sortedCellAttributes(cv).map(\.frame.minX), [0, 110, 220])
        XCTAssertEqual(sortedCellAttributes(cv).map(\.frame.width), [100, 100, 100])
    }

    @available(iOS 13.0, *)
    func test_multi_section_layout_sections_stacked_vertically() {
        // Given — Section 0: 1-col vertical h=80, Section 1: 2-col horizontal h=120
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .vertical,
                itemSize: .uniform(columns: 1, height: 80)
            ),
            SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 2, height: 120)
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(1), cellType: TestBannerCell.self)
            }
            builder.section {
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        let allAttrs = sortedCellAttributes(cv)
        let s0 = allAttrs.filter { $0.indexPath.section == 0 }
        let s1 = allAttrs.filter { $0.indexPath.section == 1 }

        guard !s0.isEmpty else { return XCTFail("Section 0 should have cells") }
        guard s1.count >= 2 else { return XCTFail("Section 1 should have 2 cells, got \(s1.count)") }

        // Then - Section 0: full-width, 80pt height
        XCTAssertEqual(s0[0].frame.width, 375, accuracy: 1)
        XCTAssertEqual(s0[0].frame.height, 80, accuracy: 1)

        // Then - Section 1: half-width grid, 120pt height
        XCTAssertEqual(s1[0].frame.width, 375.0 / 2.0, accuracy: 1)
        XCTAssertEqual(s1[0].frame.height, 120, accuracy: 1)

        // Then - Section 1 below Section 0
        XCTAssertGreaterThan(s1[0].frame.origin.y, s0[0].frame.origin.y)

        // Then - Section 1 items side-by-side
        XCTAssertEqual(s1[0].frame.origin.y, s1[1].frame.origin.y, accuracy: 1)
        XCTAssertLessThan(s1[0].frame.origin.x, s1[1].frame.origin.x)

        // 80 + 120 = 200pt total content height
        XCTAssertEqual(cv.contentSize.height, 200, accuracy: 1)
    }

    // MARK: - Orthogonal Scrolling

    @available(iOS 13.0, *)
    func test_horizontal_paging_section_cell_dimensions() {
        // Given — 3 columns with paging
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(
            sections: [SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 3, height: 180),
                scrolling: .paging
            )]
        )
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(6), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        let expectedWidth = 375.0 / 3.0

        let attrs = sortedCellAttributes(cv)
        guard !attrs.isEmpty else { return XCTFail("Cells should exist") }

        // Then
        XCTAssertEqual(attrs[0].frame.height, 180, accuracy: 1)
        XCTAssertEqual(attrs[0].frame.width, expectedWidth, accuracy: 1)
        XCTAssertEqual(attrs[5].frame.origin.x, expectedWidth * 5, accuracy: 1)
    }

    // MARK: - Uniform Across Siblings (iOS 17+)

    @available(iOS 17.0, *)
    func test_uniform_siblings_have_matching_heights() {
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 2, height: 100),
                isUniformAcrossSiblings: true,
                uniformEstimatedHeight: 120
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        let attrs = sortedCellAttributes(cv)
        guard attrs.count >= 2 else { return XCTFail("Should have cells") }

        XCTAssertEqual(attrs[0].frame.height, attrs[1].frame.height, accuracy: 1,
                       "Uniform siblings should have matching heights")
        XCTAssertEqual(attrs[0].frame.width, 375.0 / 2.0, accuracy: 1)
    }

    // MARK: - Orthogonal Scrolling: Items Laid Out Horizontally

    @available(iOS 13.0, *)
    func test_orthogonal_paging_items_laid_out_in_single_horizontal_strip() {
        // Given — 5 full-width items in a paging orthogonal section
        // each 375pt -> total 1875pt > 375pt viewport
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 1, height: 200),
                scrolling: .paging
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(5), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        let attrs = sortedCellAttributes(cv)
        guard attrs.count >= 2, let last = attrs.last else {
            return XCTFail("At least 2 orthogonal items should be laid out, got \(attrs.count)")
        }

        // Then - Each item should be 375pt wide (fractionalWidth 1/1)
        XCTAssertEqual(attrs[0].frame.width, 375, accuracy: 1)

        // Then - All items should share the same Y (single horizontal strip)
        let baseY = attrs[0].frame.origin.y
        for attr in attrs {
            XCTAssertEqual(attr.frame.origin.y, baseY, accuracy: 1,
                           "Orthogonal item \(attr.indexPath.item) should be on the same Y")
        }

        // Then - Each subsequent item should start where the previous one ends
        for i in 1..<attrs.count {
            XCTAssertEqual(
                attrs[i].frame.origin.x, attrs[i - 1].frame.maxX, accuracy: 1,
                "Item \(i) should start where item \(i - 1) ends"
            )
        }

        // Then - Last item's right edge should exceed the 375pt viewport
        XCTAssertGreaterThan(last.frame.maxX, 375,
                             "Orthogonal content should extend beyond viewport width")
    }

    // MARK: - Orthogonal Scrolling: .continuous Behavior

    @available(iOS 13.0, *)
    func test_orthogonal_continuous_items_share_same_y_and_extend() {
        // Given — continuous scrolling with 2 columns, 6 items
        // group = fractionalWidth(1.0) with 2 items -> 3 groups total
        // total horizontal content = 3 * 375 = 1125pt
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 2, height: 150),
                scrolling: .continuous
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(6), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        let attrs = sortedCellAttributes(cv)
        guard attrs.count >= 2 else {
            return XCTFail("Should have at least first group items, got \(attrs.count)")
        }

        // All items at the same Y
        let baseY = attrs[0].frame.origin.y
        for attr in attrs {
            XCTAssertEqual(attr.frame.origin.y, baseY, accuracy: 1)
        }

        // Each item width = 375 / 2 = 187.5
        XCTAssertEqual(attrs[0].frame.width, 375.0 / 2.0, accuracy: 1)
        XCTAssertEqual(attrs[0].frame.height, 150, accuracy: 1)

        // Content extends beyond viewport
        if let last = attrs.last {
            XCTAssertGreaterThan(last.frame.maxX, 375)
        }
    }

    // MARK: - Orthogonal Scrolling: .groupPaging Behavior

    @available(iOS 13.0, *)
    func test_orthogonal_group_paging_items_laid_out_horizontally() {
        // Given — groupPaging with 3 columns, 9 items -> 3 groups
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 3, height: 180),
                scrolling: .groupPaging
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(9), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        let attrs = sortedCellAttributes(cv)
        guard attrs.count >= 3 else {
            return XCTFail("First group (3 items) should be laid out, got \(attrs.count)")
        }

        // First group: 3 items side by side, each 375/3 = 125pt
        let expectedWidth = 375.0 / 3.0
        for i in 0..<3 {
            XCTAssertEqual(attrs[i].frame.width, expectedWidth, accuracy: 1)
            XCTAssertEqual(attrs[i].frame.height, 180, accuracy: 1)
        }

        // Same Y for first group
        XCTAssertEqual(attrs[0].frame.origin.y, attrs[1].frame.origin.y, accuracy: 1)
        XCTAssertEqual(attrs[1].frame.origin.y, attrs[2].frame.origin.y, accuracy: 1)

        // Left-to-right within the first group
        XCTAssertLessThan(attrs[0].frame.origin.x, attrs[1].frame.origin.x)
        XCTAssertLessThan(attrs[1].frame.origin.x, attrs[2].frame.origin.x)

        // If second group visible, it should start after the first group
        if attrs.count >= 6 {
            XCTAssertGreaterThan(
                attrs[3].frame.origin.x, attrs[2].frame.origin.x,
                "Second group should start after first group"
            )
        }
    }

    // MARK: - Orthogonal Scrolling: .groupPagingCentered Behavior

    @available(iOS 13.0, *)
    func test_orthogonal_group_paging_centered_same_y_and_height() {
        // Given — groupPagingCentered with 2 columns, 6 items
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 2, height: 160),
                scrolling: .groupPagingCentered
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(6), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        let attrs = sortedCellAttributes(cv)
        guard attrs.count >= 2 else {
            return XCTFail("Should have at least first group, got \(attrs.count)")
        }

        // All share same Y
        let baseY = attrs[0].frame.origin.y
        for attr in attrs {
            XCTAssertEqual(attr.frame.origin.y, baseY, accuracy: 1)
            XCTAssertEqual(attr.frame.height, 160, accuracy: 1)
        }

        // Half-width items
        XCTAssertEqual(attrs[0].frame.width, 375.0 / 2.0, accuracy: 1)
    }

    // MARK: - Orthogonal Scrolling: .continuousGroupLeadingBoundary Behavior

    @available(iOS 13.0, *)
    func test_orthogonal_continuous_group_leading_boundary() {
        // Given — continuousGroupLeadingBoundary, 1 column (full-width pages), 4 items
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 1, height: 220),
                scrolling: .continuousGroupLeadingBoundary
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        let attrs = sortedCellAttributes(cv)
        guard attrs.count >= 2 else {
            return XCTFail("Should have multiple items, got \(attrs.count)")
        }

        // Full-width items
        XCTAssertEqual(attrs[0].frame.width, 375, accuracy: 1)
        XCTAssertEqual(attrs[0].frame.height, 220, accuracy: 1)

        // Sequential horizontal arrangement
        for i in 1..<attrs.count {
            XCTAssertGreaterThan(attrs[i].frame.origin.x, attrs[i - 1].frame.origin.x)
        }
    }

    // MARK: - Mixed Layout: Vertical Main + Horizontal Orthogonal Sections

    @available(iOS 13.0, *)
    func test_mixed_vertical_and_orthogonal_sections_stacked() {
        // Given
        // Section 0: vertical single-column (normal vertical scroll), h=80
        // Section 1: horizontal paging carousel (orthogonal scroll), h=200
        // Section 2: vertical single-column (normal vertical scroll), h=60
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .vertical,
                itemSize: .uniform(columns: 1, height: 80)
            ),
            SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 1, height: 200),
                scrolling: .paging
            ),
            SSCompositionalLayoutSection(
                direction: .vertical,
                itemSize: .uniform(columns: 1, height: 60)
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
            builder.section {
                builder.cells(makeSampleBanners(5), cellType: TestBannerCell.self)
            }
            builder.section {
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        // --- Section 0: vertical list ---
        let s0 = sortedCellAttributes(cv, section: 0)
        guard s0.count == 2 else {
            return XCTFail("Section 0 should have 2 cells, got \(s0.count)")
        }

        // Full-width, stacked vertically
        XCTAssertEqual(s0[0].frame.width, 375, accuracy: 1)
        XCTAssertEqual(s0[0].frame.height, 80, accuracy: 1)
        XCTAssertGreaterThanOrEqual(s0[1].frame.origin.y, s0[0].frame.maxY - 1)

        // --- Section 1: orthogonal carousel ---
        let s1 = sortedCellAttributes(cv, section: 1)
        guard s1.count >= 2 else {
            return XCTFail("Section 1 (carousel) should have items, got \(s1.count)")
        }

        // All carousel items at same Y, below section 0
        let carouselY = s1[0].frame.origin.y
        XCTAssertGreaterThan(carouselY, s0.last?.frame.origin.y ?? 9999,
                             "Carousel section should be below the top list")
        for attr in s1 {
            XCTAssertEqual(attr.frame.origin.y, carouselY, accuracy: 1)
            XCTAssertEqual(attr.frame.height, 200, accuracy: 1)
        }

        // Carousel items extend horizontally beyond viewport
        if let lastCarousel = s1.last {
            XCTAssertGreaterThan(lastCarousel.frame.maxX, 375,
                                 "Carousel should extend beyond viewport")
        }

        // --- Section 2: vertical list below carousel ---
        let s2 = sortedCellAttributes(cv, section: 2)
        guard !s2.isEmpty else {
            return XCTFail("Section 2 should have cells")
        }

        // Section 2 should be below section 1 (carousel takes only its height)
        XCTAssertGreaterThan(s2[0].frame.origin.y, carouselY,
                             "Bottom list should be below the carousel")
        XCTAssertEqual(s2[0].frame.width, 375, accuracy: 1)
        XCTAssertEqual(s2[0].frame.height, 60, accuracy: 1)

        // --- Overall content size ---
        // Section 0: 2 items * 80pt = 160pt
        // Section 1: carousel h=200pt (orthogonal section = 1 row)
        // Section 2: 2 items * 60pt = 120pt
        // Main scroll direction is vertical: 160 + 200 + 120 = 480pt
        XCTAssertEqual(cv.contentSize.height, 480, accuracy: 1)
    }

    @available(iOS 13.0, *)
    func test_mixed_grid_and_carousel_layout() {
        // Given
        // Section 0: 2-col horizontal grid (no orthogonal scrolling), h=100
        // Section 1: full-width paging carousel (orthogonal), h=250
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 2, height: 100)
            ),
            SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 1, height: 250),
                scrolling: .paging
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self)
            }
            builder.section {
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        // Section 0: 2-col grid -> 2 rows * 100 = 200pt
        // Section 1: carousel -> 250pt
        // Total = 450pt
        XCTAssertEqual(cv.contentSize.height, 450, accuracy: 1)

        // Grid section items: half-width
        let gridAttrs = sortedCellAttributes(cv, section: 0)
        guard !gridAttrs.isEmpty else { return XCTFail("Grid should have items") }
        XCTAssertEqual(gridAttrs[0].frame.width, 375.0 / 2.0, accuracy: 1)
        XCTAssertEqual(gridAttrs[0].frame.height, 100, accuracy: 1)

        // Carousel items: full-width, same Y, extending beyond viewport
        let carouselAttrs = sortedCellAttributes(cv, section: 1)
        guard carouselAttrs.count >= 2 else { return XCTFail("Carousel should have items") }
        XCTAssertEqual(carouselAttrs[0].frame.width, 375, accuracy: 1)
        XCTAssertEqual(carouselAttrs[0].frame.height, 250, accuracy: 1)

        let carouselY = carouselAttrs[0].frame.origin.y
        for (i, attr) in carouselAttrs.enumerated() {
            XCTAssertEqual(attr.frame.origin.x, 375 * CGFloat(i), accuracy: 1)
            XCTAssertEqual(attr.frame.origin.y, carouselY, accuracy: 1)
        }

        if let lastBanner = carouselAttrs.last, carouselAttrs.count > 1 {
            XCTAssertGreaterThan(lastBanner.frame.maxX, 375)
        }
    }

    // MARK: - Dynamic Height

    /// When `itemSize` is `.dynamic`, the layout should use TestBannerCell's
    /// `static func size(with:constrainedTo:)` which returns 100pt.
    @available(iOS 13.0, *)
    func test_dynamic_height_uses_cell_static_size() {
        // Given — dynamic sizing, cell returns 100pt
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(direction: .vertical, itemSize: .dynamic)
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        // When
        let attrs = sortedCellAttributes(cv)

        // Then — each cell should be 100pt (from TestBannerCell.size)
        XCTAssertEqual(attrs.count, 3)
        for attr in attrs {
            XCTAssertEqual(attr.frame.height, 100, accuracy: 1,
                           "Cell height should come from TestBannerCell.size(with:constrainedTo:)")
            XCTAssertEqual(attr.frame.width, 375, accuracy: 1)
        }

        // Then — content height = 3 × 100pt
        XCTAssertEqual(cv.contentSize.height, 300, accuracy: 2,
                       "Content height should be 3 × 100pt from cell's static size")
    }

    /// Explicit `.uniform` height should override the cell's static size.
    @available(iOS 13.0, *)
    func test_explicit_height_overrides_cell_static_size() {
        // Given — explicit height 200pt, even though cell returns 100pt
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .vertical,
                itemSize: .uniform(columns: 1, height: 200)
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        // When
        let attrs = sortedCellAttributes(cv)

        // Then — 200pt, not 100pt
        XCTAssertEqual(attrs.count, 2)
        for attr in attrs {
            XCTAssertEqual(attr.frame.height, 200, accuracy: 1,
                           "Explicit height should override cell's static size")
        }
    }

    /// Dynamic sizing with horizontal scrolling (carousel).
    /// Since all TestBannerCell instances return the same size (375x100),
    /// the layout uses the efficient `repeatingSubitem` path internally.
    @available(iOS 13.0, *)
    func test_dynamic_height_with_orthogonal_carousel() {
        // Given — horizontal paging, dynamic sizing
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .dynamic,
                scrolling: .paging
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(5), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        // When
        let wideAttrs = sortedCellAttributes(cv)

        // Then — items sized from cell's static size (375x100)
        XCTAssertGreaterThanOrEqual(wideAttrs.count, 1)
        for attr in wideAttrs {
            XCTAssertEqual(attr.frame.width, 375, accuracy: 1)
            XCTAssertEqual(attr.frame.height, 100, accuracy: 1)
        }
    }

    /// Mixed sections: section 0 uses explicit `.uniform`, section 1 uses `.dynamic`.
    @available(iOS 13.0, *)
    func test_mixed_explicit_and_dynamic_height_sections() {
        // Given
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [
            SSCompositionalLayoutSection(
                direction: .vertical,
                itemSize: .uniform(columns: 1, height: 50)
            ),
            SSCompositionalLayoutSection(
                direction: .vertical,
                itemSize: .dynamic
            )
        ])
        let cv = makeCollectionView(layoutKind: .compositional(config))

        _ = cv.ss.buildViewModel { builder in
            builder.section("explicit") {
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
            builder.section("dynamic") {
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        // When
        let s0 = sortedCellAttributes(cv, section: 0)
        let s1 = sortedCellAttributes(cv, section: 1)

        // Then
        XCTAssertEqual(s0.count, 2)
        XCTAssertEqual(s1.count, 2)
        // Section 0: explicit 50pt
        for attr in s0 {
            XCTAssertEqual(attr.frame.height, 50, accuracy: 1)
        }
        // Section 1: dynamic 100pt from TestBannerCell.size
        for attr in s1 {
            XCTAssertEqual(attr.frame.height, 100, accuracy: 1)
        }
    }

    // MARK: - Header / Footer Boundary Supplementary Items

    @available(iOS 13.0, *)
    func test_section_header_and_footer_are_sized_from_their_views() throws {
        // Given — header 50pt, 2 cells of 100pt, footer 30pt
        let cv = makeCompositionalCollectionView(
            sections: [SSCompositionalLayoutSection(direction: .vertical, itemSize: .uniform(columns: 1, height: 100))]
        ) { builder in
            builder.section {
                builder.header(TestHeaderData(title: "Header"), viewType: TestHeaderView.self)
                builder.footer(TestFooterData(text: "Footer"), viewType: TestFooterView.self)
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
        }

        // When
        let header = try XCTUnwrap(supplementaryAttributes(cv, kind: UICollectionView.elementKindSectionHeader).first)
        let footer = try XCTUnwrap(supplementaryAttributes(cv, kind: UICollectionView.elementKindSectionFooter).first)
        let cells = sortedCellAttributes(cv)

        // Then — header on top, footer at the bottom, both sized by size(constrainedTo:)
        XCTAssertEqual(header.frame, CGRect(x: 0, y: 0, width: 375, height: 50))
        XCTAssertEqual(try XCTUnwrap(cells.first).frame.minY, 50, accuracy: 1)
        XCTAssertEqual(footer.frame, CGRect(x: 0, y: 250, width: 375, height: 30))
        XCTAssertEqual(cv.contentSize.height, 280, accuracy: 1)

        let headerView = cv.supplementaryView(
            forElementKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: 0)
        ) as? TestHeaderView
        XCTAssertEqual(headerView?.titleLabel.text, "Header")
    }

    @available(iOS 13.0, *)
    func test_section_without_header_or_footer_has_no_boundary_items() {
        // Given
        let cv = makeCompositionalCollectionView(
            sections: [SSCompositionalLayoutSection(direction: .vertical, itemSize: .uniform(columns: 1, height: 100))]
        ) { builder in
            builder.section { builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self) }
        }

        // Then
        XCTAssertTrue(supplementaryAttributes(cv, kind: UICollectionView.elementKindSectionHeader).isEmpty)
        XCTAssertTrue(supplementaryAttributes(cv, kind: UICollectionView.elementKindSectionFooter).isEmpty)
    }

    @available(iOS 13.0, *)
    func test_header_without_size_spans_full_width() throws {
        // Given — a header whose size(constrainedTo:) returns nil
        let cv = makeCompositionalCollectionView(
            sections: [SSCompositionalLayoutSection(direction: .vertical, itemSize: .uniform(columns: 1, height: 100))]
        ) { builder in
            builder.section {
                builder.header(TestHeaderData(title: "Unsized"), viewType: UnsizedHeaderView.self)
                builder.cells(makeSampleBanners(1), cellType: TestBannerCell.self)
            }
        }

        // When
        let header = try XCTUnwrap(supplementaryAttributes(cv, kind: UICollectionView.elementKindSectionHeader).first)

        // Then — falls back to a full-width (fractionalWidth 1.0), estimated-height header
        XCTAssertEqual(header.frame.minX, 0, accuracy: 1)
        XCTAssertEqual(header.frame.width, 375, accuracy: 1)
    }

    // MARK: - Spacing & Insets

    @available(iOS 13.0, *)
    func test_section_item_spacing_line_spacing_and_insets_are_applied() throws {
        // Given — 2 columns, itemSpacing 10, lineSpacing 20, insets (5, 15, 25, 35)
        // content width = 375 - 15 - 35 = 325
        // item width = (325 - 10) / 2 = 157.5
        let cv = makeCompositionalCollectionView(
            sections: [SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 2, height: 100),
                itemSpacing: 10,
                lineSpacing: 20,
                sectionInset: UIEdgeInsets(top: 5, left: 15, bottom: 25, right: 35)
            )]
        ) { builder in
            builder.section { builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self) }
        }

        // When
        let attrs = sortedCellAttributes(cv)

        // Then
        XCTAssertEqual(attrs.count, 4)
        XCTAssertEqual(attrs[0].frame.minX, 15, accuracy: 1, "Leading inset")
        XCTAssertEqual(attrs[0].frame.minY, 5, accuracy: 1, "Top inset")
        XCTAssertEqual(attrs[0].frame.width, 157.5, accuracy: 1)
        XCTAssertEqual(attrs[1].frame.minX, attrs[0].frame.maxX + 10, accuracy: 1, "Inter-item spacing")
        XCTAssertEqual(attrs[1].frame.maxX, 375 - 35, accuracy: 1, "Trailing inset")
        XCTAssertEqual(attrs[2].frame.minY, attrs[0].frame.maxY + 20, accuracy: 1, "Inter-group spacing")
        XCTAssertEqual(cv.contentSize.height, 5 + 100 + 20 + 100 + 25, accuracy: 1, "Bottom inset")
    }

    @available(iOS 13.0, *)
    func test_dynamic_section_falls_back_to_section_info_spacing_and_insets() throws {
        // Given — no spacing/insets on the layout section; SectionInfo provides them
        let cv = makeCompositionalCollectionView(
            sections: [SSCompositionalLayoutSection(direction: .vertical, itemSize: .dynamic)]
        ) { builder in
            builder.section {
                builder.sectionInset(UIEdgeInsets(top: 7, left: 0, bottom: 11, right: 0))
                builder.minimumInteritemSpacing(9)
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }

        // When
        let attrs = sortedCellAttributes(cv)

        // Then — the vertical dynamic group spaces its items by minimumInteritemSpacing
        XCTAssertEqual(attrs.count, 3)
        XCTAssertEqual(attrs[0].frame.minY, 7, accuracy: 1, "Top inset from SectionInfo")
        XCTAssertEqual(attrs[1].frame.minY, attrs[0].frame.maxY + 9, accuracy: 1)
        XCTAssertEqual(attrs[2].frame.minY, attrs[1].frame.maxY + 9, accuracy: 1)
        XCTAssertEqual(cv.contentSize.height, 7 + 300 + 18 + 11, accuracy: 1, "Bottom inset from SectionInfo")
    }

    @available(iOS 13.0, *)
    func test_layout_section_values_take_precedence_over_section_info() throws {
        // Given — both define spacing/insets; the layout section wins
        let cv = makeCompositionalCollectionView(
            sections: [SSCompositionalLayoutSection(
                direction: .vertical,
                itemSize: .dynamic,
                itemSpacing: 4,
                sectionInset: UIEdgeInsets(top: 3, left: 0, bottom: 0, right: 0)
            )]
        ) { builder in
            builder.section {
                builder.sectionInset(UIEdgeInsets(top: 40, left: 0, bottom: 0, right: 0))
                builder.minimumInteritemSpacing(30)
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
        }

        // When
        let attrs = sortedCellAttributes(cv)

        // Then
        XCTAssertEqual(attrs.count, 2)
        XCTAssertEqual(attrs[0].frame.minY, 3, accuracy: 1)
        XCTAssertEqual(attrs[1].frame.minY, attrs[0].frame.maxY + 4, accuracy: 1)
    }

    // MARK: - Supplementary Content Insets Reference (iOS 16+)

    @available(iOS 16.0, *)
    func test_content_insets_reference_controls_header_insets() throws {
        // Given — a full-width (fractional) header in a section with leading inset 20
        func headerFrame(
            _ reference: SSCompositionalLayoutSection.ContentInsetsReference
        ) throws -> (frame: CGRect, cv: UICollectionView) {
            let cv = makeCompositionalCollectionView(
                sections: [SSCompositionalLayoutSection(
                    direction: .vertical,
                    itemSize: .uniform(columns: 1, height: 100),
                    sectionInset: UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 0),
                    contentInsetsReference: reference
                )]
            ) { builder in
                builder.section {
                    builder.header(TestHeaderData(title: "Header"), viewType: UnsizedHeaderView.self)
                    builder.cells(makeSampleBanners(1), cellType: TestBannerCell.self)
                }
            }
            let header = try XCTUnwrap(supplementaryAttributes(cv, kind: UICollectionView.elementKindSectionHeader).first)
            return (header.frame, cv)
        }

        // When
        let none = try headerFrame(.none)
        let layoutMargins = try headerFrame(.layoutMargins)
        let safeArea = try headerFrame(.safeArea)

        // Then — .none spans the container; .layoutMargins / .safeArea inset the header by them
        XCTAssertEqual(none.frame.minX, 0, accuracy: 1)
        XCTAssertEqual(none.frame.width, 375, accuracy: 1)

        let margins = layoutMargins.cv.layoutMargins
        XCTAssertGreaterThan(margins.left, 0, "Precondition: the collection view has horizontal layout margins")
        XCTAssertEqual(layoutMargins.frame.minX, margins.left, accuracy: 1)
        XCTAssertEqual(layoutMargins.frame.width, 375 - margins.left - margins.right, accuracy: 1)

        XCTAssertEqual(safeArea.frame.minX, safeArea.cv.safeAreaInsets.left, accuracy: 1)
    }

    @available(iOS 16.0, *)
    func test_automatic_content_insets_reference_keeps_header_inside_section_insets() throws {
        // Given — the default reference (.automatic) and a leading inset of 20
        let cv = makeCompositionalCollectionView(
            sections: [SSCompositionalLayoutSection(
                direction: .vertical,
                itemSize: .uniform(columns: 1, height: 100),
                sectionInset: UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 0)
            )]
        ) { builder in
            builder.section {
                builder.header(TestHeaderData(title: "Header"), viewType: UnsizedHeaderView.self)
                builder.cells(makeSampleBanners(1), cellType: TestBannerCell.self)
            }
        }

        // When
        let header = try XCTUnwrap(supplementaryAttributes(cv, kind: UICollectionView.elementKindSectionHeader).first)

        // Then — like UIKit's default (and iOS 13–15), the header follows
        // the section insets, lined up with the cells
        XCTAssertEqual(header.frame.minX, 20, accuracy: 1)
        XCTAssertEqual(header.frame.width, 355, accuracy: 1)
    }

    // MARK: - Orthogonal Scrolling Properties (iOS 17+)

    @available(iOS 17.0, *)
    func test_orthogonal_scrolling_properties_are_applied_to_section_scroll_view() throws {
        // Given
        let cv = makeCompositionalCollectionView(
            sections: [SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 1, height: 200),
                scrolling: .continuous,
                orthogonalScrollingProperties: .init(decelerationRateValue: 0.99, bounce: .never)
            )]
        ) { builder in
            builder.section { builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self) }
        }

        // When
        let scroller = try XCTUnwrap(orthogonalScrollViews(in: cv).first, "Orthogonal section should host a scroll view")

        // Then
        XCTAssertEqual(scroller.decelerationRate.rawValue, 0.99, accuracy: 0.0001)
        XCTAssertFalse(scroller.bounces, ".never should disable bouncing")
    }

    @available(iOS 17.0, *)
    func test_orthogonal_scrolling_properties_default_when_nil() throws {
        // Given
        let cv = makeCompositionalCollectionView(
            sections: [SSCompositionalLayoutSection(
                direction: .horizontal,
                itemSize: .uniform(columns: 1, height: 200),
                scrolling: .continuous
            )]
        ) { builder in
            builder.section { builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self) }
        }

        // When
        let scroller = try XCTUnwrap(orthogonalScrollViews(in: cv).first)

        // Then — UIKit defaults
        XCTAssertEqual(scroller.decelerationRate.rawValue, UIScrollView.DecelerationRate.normal.rawValue, accuracy: 0.0001)
        XCTAssertTrue(scroller.bounces)
    }

    // MARK: - Visible Items Invalidation Handler

    @available(iOS 13.0, *)
    func test_visible_items_invalidation_handler_is_installed_on_its_section_only() {
        // Given
        let recorder = InvalidationRecorder()
        let cv = makeCollectionView(layoutKind: .compositional(twoOrthogonalSectionsConfig()))
        cv.ss.onVisibleItemsInvalidation(section: 1) { items, _, _ in
            recorder.record("section1", items)
        }

        // When
        layOutTwoOrthogonalSections(cv)

        // Then
        XCTAssertFalse(recorder.calls.isEmpty, "Handler should run during layout")
        XCTAssertEqual(recorder.sections(for: "section1"), [1], "Handler should only receive items of section 1")
    }

    @available(iOS 13.0, *)
    func test_global_visible_items_invalidation_handler_applies_to_sections_without_own_handler() {
        // Given
        let recorder = InvalidationRecorder()
        let cv = makeCollectionView(layoutKind: .compositional(twoOrthogonalSectionsConfig()))
        cv.ss.onVisibleItemsInvalidation { items, _, _ in
            recorder.record("global", items)
        }
        cv.ss.onVisibleItemsInvalidation(section: 0) { items, _, _ in
            recorder.record("section0", items)
        }

        // When
        layOutTwoOrthogonalSections(cv)

        // Then — the per-section handler overrides the global one for section 0
        XCTAssertEqual(recorder.sections(for: "section0"), [0])
        XCTAssertEqual(recorder.sections(for: "global"), [1])
    }

    @available(iOS 13.0, *)
    func test_visible_items_invalidation_handler_runs_when_orthogonal_section_scrolls() throws {
        // Given
        let recorder = InvalidationRecorder()
        let cv = makeCollectionView(layoutKind: .compositional(twoOrthogonalSectionsConfig()))
        cv.ss.onVisibleItemsInvalidation(section: 0) { items, offset, _ in
            recorder.record("section0", items, offset: offset)
        }
        layOutTwoOrthogonalSections(cv)
        let scroller = try XCTUnwrap(orthogonalScrollViews(in: cv).min { $0.frame.minY < $1.frame.minY })
        recorder.reset()

        // When
        scroller.contentOffset = CGPoint(x: 120, y: 0)
        cv.layoutIfNeeded()

        // Then
        XCTAssertFalse(recorder.calls.isEmpty, "Scrolling the orthogonal section should invalidate its visible items")
        XCTAssertEqual(try XCTUnwrap(recorder.offsets.last).x, 120, accuracy: 1)
    }

    @available(iOS 13.0, *)
    func test_passing_nil_removes_visible_items_invalidation_handlers() {
        // Given
        let recorder = InvalidationRecorder()
        let cv = makeCollectionView(layoutKind: .compositional(twoOrthogonalSectionsConfig()))
        cv.ss.onVisibleItemsInvalidation(section: 0) { items, _, _ in
            recorder.record("section0", items)
        }
        cv.ss.onVisibleItemsInvalidation { items, _, _ in
            recorder.record("global", items)
        }

        // When
        cv.ss.onVisibleItemsInvalidation(section: 0, nil)
        cv.ss.onVisibleItemsInvalidation(nil)
        layOutTwoOrthogonalSections(cv)

        // Then
        XCTAssertTrue(recorder.calls.isEmpty, "Removed handlers should not be installed on any section")
    }

    // MARK: - Helpers

    @available(iOS 13.0, *)
    private func makeCompositionalCollectionView(
        sections: [SSCompositionalLayoutSection],
        build: (SSCollectionViewModel.Builder) -> Void
    ) -> UICollectionView {
        let config = SSCollectionViewPresenter.CompositionalLayoutConfig(sections: sections)
        let cv = makeCollectionView(layoutKind: .compositional(config))
        _ = cv.ss.buildViewModel(build)
        cv.reloadData()
        attachToWindow(cv)
        return cv
    }

    @available(iOS 13.0, *)
    private func twoOrthogonalSectionsConfig() -> SSCollectionViewPresenter.CompositionalLayoutConfig {
        let section = SSCompositionalLayoutSection(
            direction: .horizontal,
            itemSize: .uniform(columns: 2, height: 150),
            scrolling: .continuous
        )
        return SSCollectionViewPresenter.CompositionalLayoutConfig(sections: [section, section])
    }

    private func layOutTwoOrthogonalSections(_ cv: UICollectionView) {
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(makeSampleBanners(6), cellType: TestBannerCell.self) }
            builder.section { builder.cells(makeSampleBanners(6), cellType: TestBannerCell.self) }
        }
        cv.reloadData()
        attachToWindow(cv)
    }

    private func supplementaryAttributes(_ cv: UICollectionView, kind: String) -> [UICollectionViewLayoutAttributes] {
        (cv.collectionViewLayout.layoutAttributesForElements(
            in: CGRect(x: -5000, y: -5000, width: 50000, height: 50000)
        ) ?? []).filter {
            $0.representedElementCategory == .supplementaryView && $0.representedElementKind == kind
        }
    }

    /// Scroll views UIKit embeds in the collection view for orthogonally scrolling sections.
    private func orthogonalScrollViews(in cv: UICollectionView) -> [UIScrollView] {
        cv.subviews.compactMap { $0 as? UIScrollView }
    }
}

// MARK: - Test Doubles

/// Records every `visibleItemsInvalidationHandler` invocation.
@MainActor
private final class InvalidationRecorder {
    private(set) var calls: [(tag: String, sections: Set<Int>)] = []
    private(set) var offsets: [CGPoint] = []

    func record(_ tag: String, _ items: [NSCollectionLayoutVisibleItem], offset: CGPoint? = nil) {
        calls.append((tag, Set(items.map(\.indexPath.section))))
        if let offset { offsets.append(offset) }
    }

    func sections(for tag: String) -> Set<Int> {
        calls.filter { $0.tag == tag }.reduce(into: Set<Int>()) { $0.formUnion($1.sections) }
    }

    func reset() {
        calls.removeAll()
        offsets.removeAll()
    }
}

/// A header that provides no size, so the layout falls back to a
/// full-width, estimated-height boundary item.
private final class UnsizedHeaderView: UICollectionReusableView, SSCollectionReusableViewProtocol {
    static func size(with input: TestHeaderData?, constrainedTo parentSize: CGSize?) -> CGSize? { nil }

    var configurer: (UnsizedHeaderView, TestHeaderData) -> Void {
        { _, _ in }
    }
}
