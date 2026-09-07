//
//  ListLayoutTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2024/06/23.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

@MainActor
final class ListLayoutTests: XCTestCase {
    typealias Config = SSCollectionViewPresenter.ListLayoutConfig
    // MARK: - ListLayoutConfig Init

    @available(iOS 14.0, *)
    func test_list_layout_config_default_values() {
        // When
        let config = Config()

        // Then
        XCTAssertEqual(config.appearance, .plain)
        XCTAssertTrue(config.showsSeparators)
        XCTAssertEqual(config.headerMode, .none)
        XCTAssertEqual(config.footerMode, .none)
    }

    // MARK: - Make Layout

    @available(iOS 14.0, *)
    func test_list_layout_config_make_layout_grouped() throws {
        // Given
        let config = Config(appearance: .grouped)

        // When
        let cv = makeLaidOutListCollectionView(config: config)
        let first = try XCTUnwrap(sortedCellAttributes(cv).first)

        // Then — grouped: full-width cells, pushed down by the section's top spacing
        XCTAssertEqual(first.frame.minX, 0, accuracy: 1)
        XCTAssertEqual(first.frame.width, 375, accuracy: 1)
        XCTAssertGreaterThan(first.frame.minY, 0, "Grouped list should add top spacing above the section")
    }

    @available(iOS 14.0, *)
    func test_list_layout_config_make_layout_inset_grouped() throws {
        // Given
        let config = Config(appearance: .insetGrouped)

        // When
        let cv = makeLaidOutListCollectionView(config: config)
        let first = try XCTUnwrap(sortedCellAttributes(cv).first)

        // Then — inset grouped: horizontally inset cells with section top spacing
        XCTAssertGreaterThan(first.frame.minX, 0, "Inset grouped cells should be inset from the leading edge")
        XCTAssertLessThan(first.frame.width, 375, "Inset grouped cells should be narrower than the container")
        XCTAssertGreaterThan(first.frame.minY, 0, "Inset grouped list should add top spacing above the section")
    }

    @available(iOS 14.0, *)
    func test_list_layout_config_make_layout_sidebar_appearances() throws {
        for appearance in [Config.Appearance.sidebar, .sidebarPlain] {
            // Given
            let config = Config(appearance: appearance)

            // When
            let cv = makeLaidOutListCollectionView(config: config)
            let first = try XCTUnwrap(sortedCellAttributes(cv).first)

            // Then — sidebar styles inset cells horizontally but add no section top spacing
            XCTAssertGreaterThan(first.frame.minX, 0, "\(appearance): cells should be inset from the leading edge")
            XCTAssertLessThan(first.frame.width, 375, "\(appearance): cells should be narrower than the container")
            XCTAssertEqual(first.frame.minY, 0, accuracy: 1, "\(appearance): no top spacing above the section")
        }
    }

    @available(iOS 14.0, *)
    func test_list_layout_config_with_separators_disabled() {
        // Given
        let shown = makeLaidOutListCollectionView(config: Config(appearance: .plain))
        let hidden = makeLaidOutListCollectionView(config: Config(appearance: .plain, showsSeparators: false))

        // When
        let shownSeparators = separatorAttributes(shown)
        let hiddenSeparators = separatorAttributes(hidden)

        // Then
        XCTAssertFalse(shownSeparators.isEmpty, "Default config should lay out separators")
        XCTAssertTrue(hiddenSeparators.isEmpty, "showsSeparators: false should remove all separators")
    }

    @available(iOS 14.0, *)
    func test_list_layout_config_with_supplementary_header_and_footer() {
        // Given
        let config = Config(
            appearance: .grouped,
            headerMode: .supplementary,
            footerMode: .supplementary
        )

        // When
        let cv = makeLaidOutListCollectionView(config: config)

        // Then
        XCTAssertEqual(supplementaryAttributes(cv, kind: UICollectionView.elementKindSectionHeader).count, 1)
        XCTAssertEqual(supplementaryAttributes(cv, kind: UICollectionView.elementKindSectionFooter).count, 1)
    }

    // MARK: - Separator Configuration (iOS 14.5+)

    @available(iOS 14.5, *)
    func test_separator_configuration_default_matches_list_appearance() {
        // Given
        let pairs: [(Config.Appearance, UICollectionLayoutListConfiguration.Appearance)] = [
            (.plain, .plain),
            (.grouped, .grouped),
            (.insetGrouped, .insetGrouped),
            (.sidebar, .sidebar),
            (.sidebarPlain, .sidebarPlain)
        ]

        for (appearance, listAppearance) in pairs {
            // When
            let config = Config(appearance: appearance)

            // Then — without an explicit value, the default follows the list appearance
            XCTAssertEqual(
                config.separatorConfiguration,
                UIListSeparatorConfiguration(listAppearance: listAppearance),
                "\(appearance)"
            )
        }
    }

    @available(iOS 14.5, *)
    func test_separator_configuration_is_applied_to_layout() throws {
        // Given — separators hidden through the separator configuration only
        var config = Config(appearance: .plain)
        var separatorConfiguration = UIListSeparatorConfiguration(listAppearance: .plain)
        separatorConfiguration.topSeparatorVisibility = .hidden
        separatorConfiguration.bottomSeparatorVisibility = .hidden
        config.separatorConfiguration = separatorConfiguration

        // When
        let shown = makeLaidOutListCollectionView(config: Config(appearance: .plain))
        let hidden = makeLaidOutListCollectionView(config: config)

        // Then
        XCTAssertEqual(config.separatorConfiguration.bottomSeparatorVisibility, .hidden)
        XCTAssertFalse(visibleSeparatorAttributes(shown).isEmpty, "Default config should show separators")
        XCTAssertTrue(visibleSeparatorAttributes(hidden).isEmpty,
                      "Hidden separator visibility should be applied to the produced layout")
    }

    @available(iOS 14.5, *)
    func test_item_separator_handler_is_invoked_during_layout() {
        // Given
        var config = Config(appearance: .plain)
        XCTAssertNil(config.itemSeparatorHandler, "No handler by default")
        var visitedIndexPaths = Set<IndexPath>()
        config.itemSeparatorHandler = { indexPath, separatorConfiguration in
            visitedIndexPaths.insert(indexPath)
            return separatorConfiguration
        }
        XCTAssertNotNil(config.itemSeparatorHandler)

        // When
        _ = makeLaidOutListCollectionView(config: config)

        // Then — the handler is consulted for each laid-out item
        XCTAssertEqual(visitedIndexPaths, [IndexPath(item: 0, section: 0), IndexPath(item: 1, section: 0)])
    }

    @available(iOS 14.5, *)
    func test_item_separator_handler_result_is_applied_to_layout() {
        // Given — the handler hides every separator
        var config = Config(appearance: .plain)
        config.itemSeparatorHandler = { _, separatorConfiguration in
            var hiddenConfiguration = separatorConfiguration
            hiddenConfiguration.topSeparatorVisibility = .hidden
            hiddenConfiguration.bottomSeparatorVisibility = .hidden
            return hiddenConfiguration
        }

        // When
        let cv = makeLaidOutListCollectionView(config: config)

        // Then
        XCTAssertFalse(separatorAttributes(cv).isEmpty, "Separators are still laid out")
        XCTAssertTrue(visibleSeparatorAttributes(cv).isEmpty, "Per-item separator configuration should hide them")
    }

    // MARK: - Header Top Padding (iOS 15+)

    @available(iOS 15.0, *)
    func test_header_top_padding_offsets_header_and_first_item() throws {
        // Given
        var noPadding = Config(appearance: .plain, headerMode: .supplementary)
        XCTAssertNil(noPadding.headerTopPadding, "No explicit padding by default")
        noPadding.headerTopPadding = 0
        var padded = Config(appearance: .plain, headerMode: .supplementary)
        padded.headerTopPadding = 40

        // When
        let noPaddingCV = makeLaidOutListCollectionView(config: noPadding)
        let paddedCV = makeLaidOutListCollectionView(config: padded)

        // Then
        XCTAssertEqual(noPadding.headerTopPadding, 0)
        let noPaddingHeader = try XCTUnwrap(supplementaryAttributes(noPaddingCV, kind: UICollectionView.elementKindSectionHeader).first)
        let paddedHeader = try XCTUnwrap(supplementaryAttributes(paddedCV, kind: UICollectionView.elementKindSectionHeader).first)
        XCTAssertEqual(paddedHeader.frame.minY - noPaddingHeader.frame.minY, 40, accuracy: 1,
                       "headerTopPadding should add space above the header")

        let noPaddingFirst = try XCTUnwrap(sortedCellAttributes(noPaddingCV).first)
        let paddedFirst = try XCTUnwrap(sortedCellAttributes(paddedCV).first)
        XCTAssertEqual(paddedFirst.frame.minY - noPaddingFirst.frame.minY, 40, accuracy: 1,
                       "The first item should move down by the same padding")
    }

    // MARK: - Setup Presenter with List Layout

    @available(iOS 14.0, *)
    func test_setup_presenter_with_list_layout() {
        // Given
        let config = Config(appearance: .insetGrouped)
        let cv = makeCollectionView(layoutKind: .list(config))

        // Then
        XCTAssertNotNil(cv.presenter)
        XCTAssertTrue(cv.collectionViewLayout is UICollectionViewCompositionalLayout)
    }

    @available(iOS 14.0, *)
    func test_setup_presenter_with_list_nil_config() {
        // Given
        let originalLayout = UICollectionViewFlowLayout()
        let cv = UICollectionView(
            frame: CGRect(x: 0, y: 0, width: 375, height: 667),
            collectionViewLayout: originalLayout
        )

        // When — nil config, should keep existing layout
        cv.ss.setupPresenter(layoutKind: .list(nil))

        // Then
        XCTAssertNotNil(cv.presenter)
        XCTAssertIdentical(cv.collectionViewLayout, originalLayout)
    }

    @available(iOS 14.0, *)
    func test_list_layout_with_viewmodel() {
        // Given
        let config = Config(appearance: .plain)
        let cv = makeCollectionView(layoutKind: .list(config))

        // When
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(5), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)

        let attrs = sortedCellAttributes(cv)

        // Then — every item is laid out at full container width
        XCTAssertEqual(attrs.count, 5)
        for attr in attrs {
            XCTAssertEqual(attr.frame.width, 375, accuracy: 1)
        }
    }

    @available(iOS 14.0, *)
    func test_list_layout_with_diffable_data_source() {
        // Given
        let config = Config(
            appearance: .insetGrouped,
            showsSeparators: true,
            headerMode: .supplementary
        )
        let cv = makeCollectionView(layoutKind: .list(config), dataSourceMode: .diffable)

        // When
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.header(TestHeaderData(title: "Test"), viewType: TestHeaderView.self)
                builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)
        attachToWindow(cv)

        // Then
        XCTAssertEqual(sortedCellAttributes(cv).count, 4)
        XCTAssertEqual(supplementaryAttributes(cv, kind: UICollectionView.elementKindSectionHeader).count, 1)
        XCTAssertTrue(supplementaryAttributes(cv, kind: UICollectionView.elementKindSectionFooter).isEmpty)

        let header = cv.supplementaryView(
            forElementKind: UICollectionView.elementKindSectionHeader,
            at: IndexPath(item: 0, section: 0)
        ) as? TestHeaderView
        XCTAssertEqual(header?.titleLabel.text, "Test", "Diffable supplementary provider should bind the header data")
    }

    @available(iOS 14.0, *)
    func test_list_layout_multiple_sections() throws {
        // Given
        let config = Config(appearance: .grouped)
        let cv = makeCollectionView(layoutKind: .list(config))

        // When
        _ = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self) }
            builder.section { builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self) }
            builder.section { builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self) }
        }
        cv.reloadData()
        attachToWindow(cv)

        // Then
        XCTAssertEqual(cv.numberOfSections, 3)
        let s0 = sortedCellAttributes(cv, section: 0)
        let s1 = sortedCellAttributes(cv, section: 1)
        let s2 = sortedCellAttributes(cv, section: 2)
        XCTAssertEqual(s0.count, 3)
        XCTAssertEqual(s1.count, 2)
        XCTAssertEqual(s2.count, 4)

        // Sections are stacked vertically in order
        let s0Bottom = try XCTUnwrap(s0.last).frame.maxY
        let s1Top = try XCTUnwrap(s1.first).frame.minY
        let s1Bottom = try XCTUnwrap(s1.last).frame.maxY
        let s2Top = try XCTUnwrap(s2.first).frame.minY
        XCTAssertGreaterThanOrEqual(s1Top, s0Bottom)
        XCTAssertGreaterThanOrEqual(s2Top, s1Bottom)
    }

    // MARK: - Helpers

    /// Builds a list-layout collection view with one section (header, footer, 2 cells)
    /// and forces a layout pass.
    @available(iOS 14.0, *)
    private func makeLaidOutListCollectionView(config: Config) -> UICollectionView {
        let cv = makeCollectionView(layoutKind: .list(config))
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.header(TestHeaderData(title: "Header"), viewType: TestHeaderView.self)
                builder.footer(TestFooterData(text: "Footer"), viewType: TestFooterView.self)
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        attachToWindow(cv)
        return cv
    }

    private func allAttributes(_ cv: UICollectionView) -> [UICollectionViewLayoutAttributes] {
        cv.collectionViewLayout.layoutAttributesForElements(
            in: CGRect(x: -5000, y: -5000, width: 50000, height: 50000)
        ) ?? []
    }

    private func supplementaryAttributes(_ cv: UICollectionView, kind: String) -> [UICollectionViewLayoutAttributes] {
        allAttributes(cv).filter {
            $0.representedElementCategory == .supplementaryView && $0.representedElementKind == kind
        }
    }

    /// List separators are laid out as decoration views whose kind contains "Separator".
    private func separatorAttributes(_ cv: UICollectionView) -> [UICollectionViewLayoutAttributes] {
        allAttributes(cv).filter {
            $0.representedElementCategory == .decorationView
                && ($0.representedElementKind?.contains("Separator") ?? false)
        }
    }

    /// Separators that are actually drawn; hidden ones stay in the layout with `isHidden == true`.
    private func visibleSeparatorAttributes(_ cv: UICollectionView) -> [UICollectionViewLayoutAttributes] {
        separatorAttributes(cv).filter { !$0.isHidden }
    }
}
