//
//  DiffableDataSourceTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2024/06/11.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

@MainActor
final class DiffableDataSourceTests: XCTestCase {
    private typealias SectionInfo = SSCollectionViewModel.SectionInfo
    private typealias CellInfo = SSCollectionViewModel.CellInfo

    /// Returns the snapshot currently applied to the collection view's
    /// diffable data source (not the presenter's pending snapshot).
    private func appliedSnapshot(
        of cv: UICollectionView
    ) throws -> NSDiffableDataSourceSnapshot<SectionInfo, CellInfo> {
        let dataSource = try XCTUnwrap(
            cv.dataSource as? UICollectionViewDiffableDataSource<SectionInfo, CellInfo>,
            "Diffable mode should install a UICollectionViewDiffableDataSource"
        )
        return dataSource.snapshot()
    }

    private func titleOfCell(_ cv: UICollectionView, at indexPath: IndexPath) -> String? {
        (cv.cellForItem(at: indexPath) as? TestBannerCell)?.titleLabel.text
    }

    // MARK: - Setup with Diffable Mode

    func test_setup_with_diffable_mode_creates_presenter() {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)

        // Then
        XCTAssertNotNil(cv.presenter)
    }

    func test_diffable_mode_does_not_set_traditional_data_source() {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)

        // Then — diffable data source owns the data source, not the presenter
        XCTAssertFalse(cv.dataSource === cv.presenter,
                       "In diffable mode, presenter should not be the dataSource")
        XCTAssertTrue(cv.dataSource is UICollectionViewDiffableDataSource<SectionInfo, CellInfo>)
    }

    // MARK: - Snapshot Application

    func test_apply_snapshot_with_diffable_mode() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let vm = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(5), cellType: TestBannerCell.self)
            }
        }
        XCTAssertEqual(try appliedSnapshot(of: cv).numberOfSections, 0,
                       "Building a view model alone should not apply the snapshot")

        // When
        cv.ss.applySnapshot(animated: false)

        // Then
        let snapshot = try appliedSnapshot(of: cv)
        XCTAssertEqual(snapshot.sectionIdentifiers, vm.sections)
        XCTAssertEqual(snapshot.numberOfItems, 5)
        XCTAssertEqual(snapshot.itemIdentifiers(inSection: vm[0]), vm[0].items)
        XCTAssertEqual(cv.numberOfSections, 1)
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 5)
    }

    // MARK: - Multiple Sections

    func test_apply_snapshot_with_multiple_sections() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let vm = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
            builder.section {
                builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self)
            }
            builder.section {
                builder.cells(makeSampleBanners(1), cellType: TestBannerCell.self)
            }
        }

        // When
        cv.ss.applySnapshot(animated: false)

        // Then
        let snapshot = try appliedSnapshot(of: cv)
        XCTAssertEqual(snapshot.sectionIdentifiers, vm.sections)
        XCTAssertEqual(snapshot.numberOfItems(inSection: vm[0]), 2)
        XCTAssertEqual(snapshot.numberOfItems(inSection: vm[1]), 4)
        XCTAssertEqual(snapshot.numberOfItems(inSection: vm[2]), 1)
        XCTAssertEqual(cv.numberOfSections, 3)
        XCTAssertEqual(cv.numberOfItems(inSection: 1), 4)
    }

    // MARK: - Snapshot Update After ViewModel Change

    func test_snapshot_updates_when_viewmodel_changes() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        _ = cv.ss.buildViewModel { builder in
            builder.section("Test") {
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)
        XCTAssertEqual(try appliedSnapshot(of: cv).numberOfItems, 3)

        // When — replace with new viewmodel
        let newVM = cv.ss.buildViewModel { builder in
            builder.section("Test") {
                builder.cells(makeSampleBanners(7), cellType: TestBannerCell.self)
            }
        }
        XCTAssertEqual(try appliedSnapshot(of: cv).numberOfItems, 3,
                       "The new view model should not be visible until applySnapshot")
        cv.ss.applySnapshot(animated: true)

        // Then
        let snapshot = try appliedSnapshot(of: cv)
        XCTAssertEqual(snapshot.numberOfItems, 7)
        XCTAssertEqual(snapshot.itemIdentifiers, newVM[0].items)
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 7)
    }

    // MARK: - Diffable with Headers and Footers

    func test_diffable_snapshot_with_headers_and_footers() {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.header(TestHeaderData(title: "TestHeader"), viewType: TestHeaderView.self)
                builder.footer(TestFooterData(text: "TestFooter"), viewType: TestFooterView.self)
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }

        // When
        cv.ss.applySnapshot(animated: false)
        cv.layoutIfNeeded()

        // Then — the supplementary view provider binds header/footer data
        let header = cv.supplementaryView(
            forElementKind: UICollectionView.elementKindSectionHeader,
            at: IndexPath(item: 0, section: 0)
        ) as? TestHeaderView
        let footer = cv.supplementaryView(
            forElementKind: UICollectionView.elementKindSectionFooter,
            at: IndexPath(item: 0, section: 0)
        ) as? TestFooterView
        XCTAssertEqual(header?.titleLabel.text, "TestHeader")
        XCTAssertEqual(footer?.textLabel.text, "TestFooter")
    }

    // MARK: - Section Snapshot (iOS 14+)

    @available(iOS 14.0, *)
    func test_apply_section_snapshot_by_identifier() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let vm = cv.ss.buildViewModel { builder in
            builder.section("Test") {
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)

        // When — apply section snapshot with new items
        let newItems = makeCellInfos(from: makeSampleBanners(5))
        cv.ss.applySectionSnapshot(newItems, toSectionIdentifier: "Test", animated: false)

        // Then
        let snapshot = try appliedSnapshot(of: cv)
        XCTAssertEqual(snapshot.itemIdentifiers(inSection: vm[0]), newItems)
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 5)
    }

    @available(iOS 14.0, *)
    func test_apply_section_snapshot_by_index() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let vm = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
            builder.section {
                builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)

        // When — apply section snapshot to second section by index
        let newItems = makeCellInfos(from: makeSampleBanners(6))
        cv.ss.applySectionSnapshot(newItems, toSectionAt: 1, animated: false)

        // Then — only the second section changes
        let snapshot = try appliedSnapshot(of: cv)
        XCTAssertEqual(snapshot.itemIdentifiers(inSection: vm[0]), vm[0].items)
        XCTAssertEqual(snapshot.itemIdentifiers(inSection: vm[1]), newItems)
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 2)
        XCTAssertEqual(cv.numberOfItems(inSection: 1), 6)
    }

    @available(iOS 14.0, *)
    func test_apply_section_snapshot_with_nonexistent_identifier_is_no_op() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let vm = cv.ss.buildViewModel { builder in
            builder.section("Test1") {
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)

        // When — apply to nonexistent section, should be no-op
        let newItems = makeCellInfos(from: makeSampleBanners(5))
        cv.ss.applySectionSnapshot(newItems, toSectionIdentifier: "Test2", animated: false)

        // Then — applied data unchanged
        let snapshot = try appliedSnapshot(of: cv)
        XCTAssertEqual(snapshot.sectionIdentifiers, vm.sections)
        XCTAssertEqual(snapshot.itemIdentifiers(inSection: vm[0]), vm[0].items)
    }

    /// Two sections (2 and 4 banners), applied; returns the view model.
    private func makeTwoSectionDiffable(_ cv: UICollectionView) -> SSCollectionViewModel {
        let vm = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
            builder.section {
                builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)
        return vm
    }

    @available(iOS 14.0, *)
    func test_apply_section_snapshot_updates_view_model() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let vm = makeTwoSectionDiffable(cv)
        let newItems = makeCellInfos(from: makeSampleBanners(6))

        // When
        cv.ss.applySectionSnapshot(newItems, toSectionAt: 1, animated: false)

        // Then — the view model holds what the screen shows; the sections
        // themselves are the same ones
        let updated = try XCTUnwrap(cv.ss.getViewModel())
        XCTAssertEqual(updated.sections, vm.sections)
        XCTAssertEqual(updated[0].items, vm[0].items)
        XCTAssertEqual(updated[1].items, newItems)
    }

    @available(iOS 14.0, *)
    func test_apply_snapshot_after_section_snapshot_keeps_new_items() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let vm = makeTwoSectionDiffable(cv)
        let newItems = makeCellInfos(from: makeSampleBanners(6))
        cv.ss.applySectionSnapshot(newItems, toSectionAt: 1, animated: false)

        // When — a later full apply
        cv.ss.applySnapshot(animated: false)

        // Then — the section snapshot is not undone
        XCTAssertEqual(try appliedSnapshot(of: cv).itemIdentifiers(inSection: vm[1]), newItems)
        XCTAssertEqual(cv.numberOfItems(inSection: 1), 6)
    }

    @available(iOS 15.0, *)
    func test_reconfigure_after_section_snapshot_keeps_new_items() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let vm = makeTwoSectionDiffable(cv)
        let newItems = makeCellInfos(from: makeSampleBanners(6))
        cv.ss.applySectionSnapshot(newItems, toSectionAt: 1, animated: false)

        // When
        cv.ss.reconfigureItems(at: [IndexPath(item: 0, section: 1)])

        // Then — reconfiguring does not bring the old items back
        XCTAssertEqual(try appliedSnapshot(of: cv).itemIdentifiers(inSection: vm[1]), newItems)
        XCTAssertEqual(cv.numberOfItems(inSection: 1), 6)
    }

    @available(iOS 14.0, *)
    func test_section_snapshot_with_new_cell_type_is_displayed_and_resolved() throws {
        // Given — a section snapshot whose items use a cell type the view
        // model did not have before
        let cv = makeCollectionView(dataSourceMode: .diffable)
        _ = makeTwoSectionDiffable(cv)
        let newItems: [SSCollectionViewModel.CellInfo] = makeSampleBanners(2).map {
            .init(BindingStore<TestBanner, RejectingBannerCell>(state: $0))
        }

        // When
        cv.ss.applySectionSnapshot(newItems, toSectionAt: 1, animated: false)
        cv.layoutIfNeeded()

        // Then — the cell is dequeued, and delegate calls use the new item
        let indexPath = IndexPath(item: 0, section: 1)
        XCTAssertTrue(cv.cellForItem(at: indexPath) is RejectingBannerCell)
        let presenter = try XCTUnwrap(cv.presenter)
        XCTAssertFalse(presenter.collectionView(cv, shouldSelectItemAt: indexPath))
    }

    // MARK: - Section Collapse

    func test_toggle_section_collapses_and_expands_in_diffable_mode() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let vm = makeTwoSectionDiffable(cv)

        // When — collapse
        let collapsed = expectation(description: "collapsed")
        var collapseResult: Bool?
        cv.ss.toggleSection(1) { isCollapsed in
            collapseResult = isCollapsed
            collapsed.fulfill()
        }
        wait(for: [collapsed], timeout: 2.0)

        // Then
        XCTAssertEqual(collapseResult, true)
        XCTAssertEqual(cv.ss.getViewModel()?[1].isCollapsed, true)
        XCTAssertEqual(try appliedSnapshot(of: cv).numberOfItems(inSection: vm[1]), 0)
        XCTAssertEqual(cv.numberOfItems(inSection: 1), 0)
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 2)
        // The items stay in the view model while hidden
        XCTAssertEqual(cv.ss.getViewModel()?[1].items, vm[1].items)

        // When — expand
        let expanded = expectation(description: "expanded")
        var expandResult: Bool?
        cv.ss.toggleSection(1) { isCollapsed in
            expandResult = isCollapsed
            expanded.fulfill()
        }
        wait(for: [expanded], timeout: 2.0)

        // Then
        XCTAssertEqual(expandResult, false)
        XCTAssertEqual(try appliedSnapshot(of: cv).itemIdentifiers(inSection: vm[1]), vm[1].items)
        XCTAssertEqual(cv.numberOfItems(inSection: 1), 4)
    }

    func test_collapsed_section_stays_hidden_through_later_snapshot_applies() throws {
        // Given — a section that is collapsed in the view model
        let cv = makeCollectionView(dataSourceMode: .diffable)
        var vm = makeTwoSectionDiffable(cv)
        vm[1].isCollapsed = true
        cv.ss.setViewModel(with: vm)

        // When
        cv.ss.applySnapshot(animated: false)

        // Then
        XCTAssertEqual(try appliedSnapshot(of: cv).numberOfItems(inSection: vm[1]), 0)
        XCTAssertEqual(cv.numberOfItems(inSection: 1), 0)
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 2)
    }

    @available(iOS 15.0, *)
    func test_reconfigure_by_identifier_skips_items_of_collapsed_sections() throws {
        // Given — one visible and one collapsed section, both with identifiers
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let withIds: ([TestBanner]) -> [CellInfo] = { banners in
            banners.map { CellInfo(BindingStore<TestBanner, TestBannerCell>(state: $0, identifier: "id-\($0.id)")) }
        }
        var vm = SSCollectionViewModel(sections: [
            SectionInfo(items: withIds([TestBanner(id: "a", title: "A")])),
            SectionInfo(items: withIds([TestBanner(id: "b", title: "B")]))
        ])
        vm[1].isCollapsed = true
        cv.ss.setViewModel(with: vm)
        cv.ss.applySnapshot(animated: false)
        cv.layoutIfNeeded()
        vm[0][0].state = TestBanner(id: "a", title: "Updated A")

        // When — the hidden item is named too
        cv.ss.reconfigureItems(identifiers: ["id-a", "id-b"])
        cv.layoutIfNeeded()

        // Then — the visible one is rebound, the hidden one is skipped
        XCTAssertEqual(titleOfCell(cv, at: IndexPath(item: 0, section: 0)), "Updated A")
        XCTAssertEqual(try appliedSnapshot(of: cv).numberOfItems(inSection: vm[1]), 0)
    }

    @available(iOS 14.0, *)
    func test_section_snapshot_on_collapsed_section_updates_items_but_stays_hidden() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        var vm = makeTwoSectionDiffable(cv)
        vm[1].isCollapsed = true
        cv.ss.setViewModel(with: vm)
        cv.ss.applySnapshot(animated: false)
        let newItems = makeCellInfos(from: makeSampleBanners(6))

        // When
        cv.ss.applySectionSnapshot(newItems, toSectionAt: 1, animated: false)

        // Then — hidden for now, shown when expanded
        XCTAssertEqual(cv.ss.getViewModel()?[1].items, newItems)
        XCTAssertEqual(cv.numberOfItems(inSection: 1), 0)
        let expanded = expectation(description: "expanded")
        cv.ss.toggleSection(1) { _ in expanded.fulfill() }
        wait(for: [expanded], timeout: 2.0)
        XCTAssertEqual(try appliedSnapshot(of: cv).itemIdentifiers(inSection: vm[1]), newItems)
    }

    // MARK: - Reconfigure Items (iOS 15+)

    @available(iOS 15.0, *)
    func test_reconfigure_items_at_index_paths() {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let vm = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(5), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)
        cv.layoutIfNeeded()
        for i in 0..<3 {
            vm[0][i].state = TestBanner(id: "\(i)", title: "Updated \(i)")
        }

        // When — reconfigure items 0 and 2 only
        cv.ss.reconfigureItems(at: [IndexPath(item: 0, section: 0), IndexPath(item: 2, section: 0)])
        cv.layoutIfNeeded()

        // Then — targeted cells are rebound, item 1 keeps its old content
        XCTAssertEqual(titleOfCell(cv, at: IndexPath(item: 0, section: 0)), "Updated 0")
        XCTAssertEqual(titleOfCell(cv, at: IndexPath(item: 1, section: 0)), "Banner 1")
        XCTAssertEqual(titleOfCell(cv, at: IndexPath(item: 2, section: 0)), "Updated 2")
    }

    @available(iOS 15.0, *)
    func test_reconfigure_items_with_out_of_bounds_index_paths() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let vm = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(18), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)
        cv.layoutIfNeeded()
        vm[0][0].state = TestBanner(id: "0", title: "Updated 0")

        // When — out of bounds index paths are skipped, valid ones still apply
        cv.ss.reconfigureItems(at: [IndexPath(item: 19, section: 0), IndexPath(item: 0, section: 0)])
        cv.layoutIfNeeded()

        // Then
        XCTAssertEqual(titleOfCell(cv, at: IndexPath(item: 0, section: 0)), "Updated 0")
        XCTAssertEqual(try appliedSnapshot(of: cv).numberOfItems, 18)
    }

    @available(iOS 15.0, *)
    func test_reconfigure_visible_items() {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let vm = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)
        cv.layoutIfNeeded()
        for i in 0..<3 {
            vm[0][i].state = TestBanner(id: "\(i)", title: "Updated \(i)")
        }

        // When
        cv.ss.reconfigureVisibleItems()
        cv.layoutIfNeeded()

        // Then
        for i in 0..<3 {
            XCTAssertEqual(titleOfCell(cv, at: IndexPath(item: i, section: 0)), "Updated \(i)")
        }
    }

    // MARK: - Reconfigure Items by Identifiers (iOS 15+)

    @available(iOS 15.0, *)
    func test_reconfigure_items_by_identifiers() {
        // Given — cells carrying identifiers
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let items = makeSampleBanners(5).map {
            CellInfo(BindingStore<TestBanner, TestBannerCell>(state: $0, identifier: "id-\($0.id)"))
        }
        cv.ss.setViewModel(with: SSCollectionViewModel(sections: [SectionInfo(items: items)]))
        cv.ss.applySnapshot(animated: false)
        cv.layoutIfNeeded()
        items[1].state = TestBanner(id: "1", title: "Updated 1")
        items[3].state = TestBanner(id: "3", title: "Updated 3")

        // When — only "id-3" matches an item; "missing" is ignored
        cv.ss.reconfigureItems(identifiers: ["id-3", "missing"])
        cv.layoutIfNeeded()

        // Then
        XCTAssertEqual(titleOfCell(cv, at: IndexPath(item: 3, section: 0)), "Updated 3")
        XCTAssertEqual(titleOfCell(cv, at: IndexPath(item: 1, section: 0)), "Banner 1",
                       "Items whose identifier was not passed should not be reconfigured")
    }

    // MARK: - Apply Snapshot Using Reload Data (iOS 15+)

    @available(iOS 15.0, *)
    func test_apply_snapshot_using_reload_data() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        let vm = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(4), cellType: TestBannerCell.self)
            }
        }
        XCTAssertEqual(try appliedSnapshot(of: cv).numberOfSections, 0)

        // When
        cv.ss.applySnapshotUsingReloadData()

        // Then
        let snapshot = try appliedSnapshot(of: cv)
        XCTAssertEqual(snapshot.sectionIdentifiers, vm.sections)
        XCTAssertEqual(snapshot.itemIdentifiers, vm[0].items)
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 4)
    }

    // MARK: - Traditional Mode

    @available(iOS 15.0, *)
    func test_diffable_only_apis_are_no_op_in_traditional_mode() {
        // Given
        let cv = makeCollectionView()
        let vm = cv.ss.buildViewModel { builder in
            builder.section("Test") {
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        cv.layoutIfNeeded()
        vm[0][0].state = TestBanner(id: "0", title: "Updated 0")

        // When — none of these should touch the traditional data source
        cv.ss.applySnapshot(animated: false)
        cv.ss.applySnapshotUsingReloadData()
        cv.ss.applySectionSnapshot(makeCellInfos(from: makeSampleBanners(5)), toSectionIdentifier: "Test", animated: false)
        cv.ss.reconfigureItems(at: [IndexPath(item: 0, section: 0)])
        cv.layoutIfNeeded()

        // Then
        XCTAssertTrue(cv.dataSource === cv.presenter)
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 3)
        XCTAssertEqual(titleOfCell(cv, at: IndexPath(item: 0, section: 0)), "Banner 0")
    }

    // MARK: - Diffable with Pagination

    func test_diffable_with_build_and_extend_viewmodel() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        _ = cv.ss.buildViewModel(page: 0, hasNext: true) { builder in
            builder.section("ProductList") {
                builder.cells(makeSampleBanners(5), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)
        XCTAssertEqual(try appliedSnapshot(of: cv).numberOfItems, 5)

        // When — extend with next page
        let vm = cv.ss.extendViewModel(page: 1, hasNext: false) { builder in
            builder.section("ProductList") {
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)

        // Then — pages merge into one section in the applied snapshot
        let snapshot = try appliedSnapshot(of: cv)
        XCTAssertEqual(snapshot.numberOfSections, 1)
        XCTAssertEqual(snapshot.numberOfItems, 8)
        XCTAssertEqual(snapshot.itemIdentifiers, vm[0].items)
        XCTAssertFalse(cv.ss.getViewModel()?.hasNext ?? true)
    }

    // MARK: - Reset ViewModel in Diffable Mode

    func test_reset_viewmodel_in_diffable_mode() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(5), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)
        XCTAssertEqual(try appliedSnapshot(of: cv).numberOfSections, 1)

        // When
        cv.ss.resetViewModel()
        cv.ss.applySnapshot(animated: false)

        // Then
        XCTAssertEqual(try appliedSnapshot(of: cv).numberOfSections, 0)
        XCTAssertEqual(cv.numberOfSections, 0)
    }

    // MARK: - Action Closures

    func test_cell_action_closure_reaches_handler_in_diffable_mode() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        var received: (indexPath: IndexPath, action: String)?
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(
                    makeSampleBanners(3),
                    cellType: TestBannerCell.self,
                    actionClosure: { indexPath, _, action, _ in
                        received = (indexPath, action)
                    }
                )
            }
        }
        cv.ss.applySnapshot(animated: false)
        cv.layoutIfNeeded()
        let cell = try XCTUnwrap(cv.cellForItem(at: IndexPath(item: 1, section: 0)))

        // When
        cell.actionClosure?("tap", nil)

        // Then
        XCTAssertEqual(received?.indexPath, IndexPath(item: 1, section: 0))
        XCTAssertEqual(received?.action, "tap")
    }

    func test_header_and_footer_action_closures_reach_handler_in_diffable_mode() throws {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        var received: [String] = []
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(1), cellType: TestBannerCell.self)
            }
            builder.section {
                builder.header(TestHeaderData(title: "H"), viewType: TestHeaderView.self) { section, _, action, _ in
                    received.append("\(action) \(section)")
                }
                builder.footer(TestFooterData(text: "F"), viewType: TestFooterView.self) { section, _, action, _ in
                    received.append("\(action) \(section)")
                }
                builder.cells(makeSampleBanners(1), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)
        cv.layoutIfNeeded()
        let indexPath = IndexPath(item: 0, section: 1)
        let header = try XCTUnwrap(cv.supplementaryView(forElementKind: UICollectionView.elementKindSectionHeader, at: indexPath))
        let footer = try XCTUnwrap(cv.supplementaryView(forElementKind: UICollectionView.elementKindSectionFooter, at: indexPath))

        // When
        header.actionClosure?("headerTap", nil)
        footer.actionClosure?("footerTap", nil)

        // Then — the closures receive the section the views belong to
        XCTAssertEqual(received, ["headerTap 1", "footerTap 1"])
    }

    // MARK: - Memory

    func test_diffable_data_source_is_released_with_the_collection_view() {
        // Given
        weak var dataSource: AnyObject?
        weak var item: SSCollectionViewModel.CellInfo?

        // When
        autoreleasepool {
            let cv = makeCollectionView(dataSourceMode: .diffable)
            cv.ss.buildViewModel { builder in
                builder.section { builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self) }
            }
            cv.ss.applySnapshot(animated: false)
            cv.layoutIfNeeded()
            dataSource = cv.dataSource
            item = cv.ss.getViewModel()?[0][0]
            XCTAssertNotNil(dataSource)
            XCTAssertNotNil(item)
        }
        drainMainQueue()

        // Then
        XCTAssertNil(dataSource)
        XCTAssertNil(item)
    }
}
