//
//  IdentityReuseTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2026/09/07.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

/// Rebuilding a diffable view model keeps the instances of items and
/// sections whose identifiers were already shown.
@MainActor
final class IdentityReuseTests: XCTestCase {
    private typealias SectionInfo = SSCollectionViewModel.SectionInfo
    private typealias CellInfo = SSCollectionViewModel.CellInfo

    // MARK: - Helpers

    private func item(_ id: String?, _ title: String) -> CellInfo {
        CellInfo(BindingStore<TestBanner, TestBannerCell>(
            state: TestBanner(id: id ?? title, title: title),
            identifier: id
        ))
    }

    private func appliedSnapshot(
        of cv: UICollectionView
    ) throws -> NSDiffableDataSourceSnapshot<SectionInfo, CellInfo> {
        try XCTUnwrap(cv.dataSource as? UICollectionViewDiffableDataSource<SectionInfo, CellInfo>).snapshot()
    }

    private func titleOfCell(_ cv: UICollectionView, at item: Int) -> String? {
        cv.layoutIfNeeded()
        return (cv.cellForItem(at: IndexPath(item: item, section: 0)) as? TestBannerCell)?.titleLabel.text
    }

    /// Builds one "list" section of banners identified by their ids.
    @discardableResult
    private func build(
        _ cv: UICollectionView,
        _ banners: [(id: String, title: String)]
    ) -> SSCollectionViewModel {
        cv.ss.buildViewModel { builder in
            builder.section("list") {
                builder.cells(banners.map { TestBanner(id: $0.id, title: $0.title) },
                              cellType: TestBannerCell.self,
                              id: \.id)
            }
        }
    }

    // MARK: - Which Items Are Kept

    func test_items_without_identifier_are_replaced() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let first = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self) }
        }
        cv.ss.applySnapshot(animated: false)

        // When
        let second = cv.ss.buildViewModel { builder in
            builder.section { builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self) }
        }

        // Then
        XCTAssertFalse(second[0][0] === first[0][0])
        XCTAssertNotEqual(second[0], first[0])
    }

    func test_duplicated_identifier_keeps_the_shown_instance_once() {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let first = build(cv, [("a", "A")])
        cv.ss.applySnapshot(animated: false)

        // When — "a" appears twice in the new data
        let second = build(cv, [("a", "A1"), ("a", "A2")])

        // Then — only the first takes the shown instance, so the snapshot
        // stays valid
        XCTAssertTrue(second[0][0] === first[0][0])
        XCTAssertFalse(second[0][1] === first[0][0])
        cv.ss.applySnapshot(animated: false)
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 2)
    }

    func test_item_with_different_cell_type_is_replaced() {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let first = build(cv, [("a", "A")])
        cv.ss.applySnapshot(animated: false)

        // When — same id, other cell type
        let second = cv.ss.buildViewModel { builder in
            builder.section("list") {
                builder.cells([TestBanner(id: "a", title: "A")], cellType: RejectingBannerCell.self, id: \.id)
            }
        }

        // Then
        XCTAssertFalse(second[0][0] === first[0][0])
    }

    func test_refreshing_a_loaded_page_keeps_its_items() {
        // Given — two pages shown
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let page: (Int, [String]) -> Void = { index, ids in
            cv.ss.loadPage(index) { builder in
                builder.section("list") {
                    builder.cells(ids.map { TestBanner(id: $0, title: $0) }, cellType: TestBannerCell.self, id: \.id)
                }
            }
        }
        page(0, ["a", "b"])
        page(1, ["c"])
        cv.ss.applySnapshot(animated: false)
        let shown = cv.ss.getViewModel()?[0].items ?? []

        // When — page 0 is loaded again, then page 1
        page(0, ["a", "b"])
        page(1, ["c"])

        // Then
        let items = cv.ss.getViewModel()?[0].items ?? []
        XCTAssertEqual(items.count, 3)
        XCTAssertTrue(zip(items, shown).allSatisfy { $0 === $1 })
    }

    // MARK: - Builder

    func test_builder_sets_item_identifiers() {
        // Given / When
        let model = SSCollectionViewModel.Builder().apply { builder in
            builder.section {
                builder.cell(TestBanner(id: "x", title: "X"), cellType: TestBannerCell.self, id: "single")
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self, id: \.id)
                builder.cells(makeSampleBanners(1), cellType: TestBannerCell.self, id: { "custom-\($0.id)" })
                builder.cells(makeSampleBanners(1), cellType: TestBannerCell.self)
            }
        }

        // Then
        XCTAssertEqual(model[0].items.map(\.identifier), ["single", "0", "1", "custom-0", nil])
    }

    // MARK: - Diffable Presenter

    func test_rebuilding_with_same_data_keeps_items_and_sections() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let first = build(cv, [("a", "A"), ("b", "B")])
        cv.ss.applySnapshot(animated: false)

        // When
        let second = build(cv, [("a", "A"), ("b", "B")])
        cv.ss.applySnapshot(animated: false)

        // Then — the shown instances are kept, and the returned model is
        // the one the presenter holds
        let snapshot = try appliedSnapshot(of: cv)
        XCTAssertEqual(snapshot.sectionIdentifiers, first.sections)
        XCTAssertTrue(snapshot.itemIdentifiers[0] === first[0][0])
        XCTAssertTrue(snapshot.itemIdentifiers[1] === first[0][1])
        XCTAssertTrue(second[0][0] === first[0][0])
        XCTAssertTrue(cv.ss.getViewModel()?[0][0] === first[0][0])
    }

    func test_rebuilding_with_new_contents_updates_kept_cells() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        build(cv, [("a", "A"), ("b", "B")])
        cv.ss.applySnapshot(animated: false)
        cv.layoutIfNeeded()
        let cellBefore = cv.cellForItem(at: IndexPath(item: 1, section: 0))

        // When — "b" gets a new title
        build(cv, [("a", "A"), ("b", "New B")])
        cv.ss.applySnapshot(animated: false)

        // Then — the same cell shows the new contents
        XCTAssertEqual(titleOfCell(cv, at: 1), "New B")
        XCTAssertEqual(titleOfCell(cv, at: 0), "A")
        if #available(iOS 15.0, *) {
            XCTAssertTrue(cv.cellForItem(at: IndexPath(item: 1, section: 0)) === cellBefore,
                          "Reconfiguring keeps the cell instead of dequeuing a new one")
        }
    }

    func test_rebuilding_with_an_inserted_item_keeps_the_others() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let first = build(cv, [("a", "A"), ("b", "B"), ("c", "C")])
        cv.ss.applySnapshot(animated: false)

        // When
        build(cv, [("a", "A"), ("x", "X"), ("b", "B"), ("c", "C")])
        cv.ss.applySnapshot(animated: false)

        // Then
        let items = try appliedSnapshot(of: cv).itemIdentifiers
        XCTAssertEqual(items.count, 4)
        XCTAssertTrue(items[0] === first[0][0])
        XCTAssertFalse(first[0].items.contains { $0 === items[1] })
        XCTAssertTrue(items[2] === first[0][1])
        XCTAssertTrue(items[3] === first[0][2])
        XCTAssertEqual(titleOfCell(cv, at: 1), "X")
    }

    func test_several_rebuilds_before_one_apply_show_the_last_contents() {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        build(cv, [("a", "A")])
        cv.ss.applySnapshot(animated: false)
        cv.layoutIfNeeded()

        // When — two rebuilds, one apply
        build(cv, [("a", "A2")])
        build(cv, [("a", "A3")])
        cv.ss.applySnapshot(animated: false)

        // Then
        XCTAssertEqual(titleOfCell(cv, at: 0), "A3")
    }

    @available(iOS 14.0, *)
    func test_section_snapshot_with_same_identifiers_updates_kept_cells() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let first = build(cv, [("a", "A"), ("b", "B")])
        cv.ss.applySnapshot(animated: false)
        cv.layoutIfNeeded()

        // When — a section snapshot with fresh items for the same ids
        cv.ss.applySectionSnapshot([item("a", "New A"), item("b", "B")],
                                   toSectionIdentifier: "list",
                                   animated: false)

        // Then — the view model, the snapshot and the cells agree
        let items = try appliedSnapshot(of: cv).itemIdentifiers
        XCTAssertTrue(items[0] === first[0][0])
        XCTAssertTrue(cv.ss.getViewModel()?[0][0] === first[0][0])
        XCTAssertEqual(titleOfCell(cv, at: 0), "New A")
    }

    func test_traditional_mode_does_not_reuse_instances() {
        // Given
        let cv = makeCollectionView()
        let first = build(cv, [("a", "A")])

        // When
        let second = build(cv, [("a", "A")])

        // Then
        XCTAssertFalse(second[0][0] === first[0][0])
    }
}

private extension SSCollectionViewModel.Builder {
    func apply(_ build: (SSCollectionViewModel.Builder) -> Void) -> SSCollectionViewModel {
        build(self)
        return self.build()
    }
}
