//
//  ActionClosureTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2026/09/07.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

/// After the data changes, action closures are the latest ones and receive
/// the position the view has now.
@MainActor
final class ActionClosureTests: XCTestCase {
    // MARK: - Helpers

    private var log: [String] = []

    /// Builds a "list" section whose closures log `tag` and the position.
    private func build(
        _ cv: UICollectionView,
        _ tag: String,
        _ ids: [String],
        leadingSection: Bool = false,
        hasFooter: Bool = true
    ) {
        cv.ss.buildViewModel { builder in
            if leadingSection {
                builder.section("leading") {
                    builder.cells([TestBanner(id: "leading", title: "leading")], cellType: TestBannerCell.self, id: \.id)
                }
            }
            builder.section("list") {
                builder.header(TestHeaderData(title: tag), viewType: TestHeaderView.self) { section, _, _, _ in
                    self.log.append("\(tag) header \(section)")
                }
                if hasFooter {
                    builder.footer(TestFooterData(text: tag), viewType: TestFooterView.self) { section, _, _, _ in
                        self.log.append("\(tag) footer \(section)")
                    }
                }
                builder.cells(ids.map { TestBanner(id: $0, title: $0) }, cellType: TestBannerCell.self, id: \.id, actionClosure: { indexPath, _, _, _ in
                    self.log.append("\(tag) cell \(indexPath.section)-\(indexPath.item)")
                })
            }
        }
    }

    private func supplementaryView(_ cv: UICollectionView, _ kind: String, section: Int) -> UICollectionReusableView? {
        cv.layoutIfNeeded()
        return cv.supplementaryView(forElementKind: kind, at: IndexPath(item: 0, section: section))
    }

    private func header(_ cv: UICollectionView, section: Int = 0) -> TestHeaderView? {
        supplementaryView(cv, UICollectionView.elementKindSectionHeader, section: section) as? TestHeaderView
    }

    private func footer(_ cv: UICollectionView, section: Int = 0) -> TestFooterView? {
        supplementaryView(cv, UICollectionView.elementKindSectionFooter, section: section) as? TestFooterView
    }

    /// Sends an action from every cell, the header and the footer of a
    /// section, and returns what the closures received.
    private func sendActions(_ cv: UICollectionView, section: Int = 0) -> [String] {
        cv.layoutIfNeeded()
        log = []
        for item in 0..<cv.numberOfItems(inSection: section) {
            cv.cellForItem(at: IndexPath(item: item, section: section))?.actionClosure?("tap", nil)
        }
        header(cv, section: section)?.actionClosure?("tap", nil)
        footer(cv, section: section)?.actionClosure?("tap", nil)
        return log
    }

    private func makeShownDiffable(_ ids: [String]) -> UICollectionView {
        let cv = makeCollectionView(dataSourceMode: .diffable)
        attachToWindow(cv)
        build(cv, "old", ids)
        cv.ss.applySnapshot(animated: false)
        cv.layoutIfNeeded()
        return cv
    }

    // MARK: - Diffable: Kept Sections

    func test_diffable_rebuild_updates_header_and_footer() {
        for animated in [false, true] {
            // Given
            let cv = makeShownDiffable(["a", "b"])

            // When — same identifiers, new header, footer and closures
            build(cv, "new", ["a", "b"])
            cv.ss.applySnapshot(animated: animated)

            // Then
            XCTAssertEqual(sendActions(cv), ["new cell 0-0", "new cell 0-1", "new header 0", "new footer 0"])
            XCTAssertEqual(header(cv)?.titleLabel.text, "new")
            XCTAssertEqual(footer(cv)?.textLabel.text, "new")
        }
    }

    func test_diffable_rebuild_with_shifted_section_reports_new_section() {
        for animated in [false, true] {
            // Given
            let cv = makeShownDiffable(["a", "b"])

            // When — another section is added in front
            build(cv, "new", ["a", "b"], leadingSection: true)
            cv.ss.applySnapshot(animated: animated)

            // Then
            XCTAssertEqual(sendActions(cv, section: 1),
                           ["new cell 1-0", "new cell 1-1", "new header 1", "new footer 1"])
        }
    }

    func test_diffable_rebuild_adds_and_removes_footer() {
        // Given — no footer at first
        let cv = makeCollectionView(dataSourceMode: .diffable)
        attachToWindow(cv)
        build(cv, "old", ["a"], hasFooter: false)
        cv.ss.applySnapshot(animated: false)
        cv.layoutIfNeeded()

        // When / Then — added
        build(cv, "new", ["a"], hasFooter: true)
        cv.ss.applySnapshot(animated: false)
        XCTAssertEqual(sendActions(cv), ["new cell 0-0", "new header 0", "new footer 0"])

        // When / Then — removed
        build(cv, "last", ["a"], hasFooter: false)
        cv.ss.applySnapshot(animated: false)
        XCTAssertEqual(sendActions(cv), ["last cell 0-0", "last header 0"])
        XCTAssertNil(footer(cv))
    }

    func test_diffable_rebuild_with_other_header_type_shows_the_new_view() throws {
        for animated in [false, true] {
            // Given
            let cv = makeShownDiffable(["a", "b"])
            let firstItem = cv.ss.getViewModel()?[0][0]

            // When — same section identifier, but the header is a TestFooterView
            cv.ss.buildViewModel { builder in
                builder.section("list") {
                    builder.header(TestFooterData(text: "new"), viewType: TestFooterView.self)
                    builder.cells(["a", "b"].map { TestBanner(id: $0, title: $0) }, cellType: TestBannerCell.self, id: \.id)
                }
            }
            cv.ss.applySnapshot(animated: animated)

            // Then — the items are still kept
            let view = supplementaryView(cv, UICollectionView.elementKindSectionHeader, section: 0)
            XCTAssertEqual(try XCTUnwrap(view as? TestFooterView).textLabel.text, "new")
            XCTAssertTrue(cv.ss.getViewModel()?[0][0] === firstItem)
            XCTAssertEqual(cv.numberOfItems(inSection: 0), 2)
        }
    }

    func test_diffable_unchanged_header_is_not_configured_again() {
        // Given — the header view was changed after it was shown
        let cv = makeShownDiffable(["a", "b"])
        header(cv)?.titleLabel.text = "edited"

        // When — only the items change
        cv.ss.removeItem(at: IndexPath(item: 0, section: 0))
        cv.ss.applySnapshot(animated: false)

        // Then
        XCTAssertEqual(header(cv)?.titleLabel.text, "edited")
    }

    // MARK: - Current Positions

    func test_diffable_inserted_item_shifts_reported_index_paths() {
        // Given
        let cv = makeShownDiffable(["a", "b"])

        // When
        cv.ss.insertItem(makeCellInfo(from: TestBanner(id: "n", title: "n")), at: IndexPath(item: 0, section: 0))
        cv.ss.applySnapshot(animated: false)

        // Then — the inserted item has no closure
        XCTAssertEqual(sendActions(cv).prefix(2), ["old cell 0-1", "old cell 0-2"])
    }

    func test_traditional_batch_insert_shifts_reported_index_paths() {
        // Given
        let cv = makeCollectionView()
        attachToWindow(cv)
        build(cv, "old", ["a", "b"])
        cv.reloadData()
        cv.layoutIfNeeded()

        // When
        cv.performBatchUpdates {
            cv.ss.insertItem(makeCellInfo(from: TestBanner(id: "n", title: "n")), at: IndexPath(item: 0, section: 0))
            cv.insertItems(at: [IndexPath(item: 0, section: 0)])
        }

        // Then
        XCTAssertEqual(sendActions(cv).prefix(2), ["old cell 0-1", "old cell 0-2"])
    }

    func test_traditional_batch_section_insert_shifts_reported_section() {
        // Given
        let cv = makeCollectionView()
        attachToWindow(cv)
        build(cv, "old", ["a"])
        cv.reloadData()
        cv.layoutIfNeeded()

        // When
        cv.performBatchUpdates {
            build(cv, "new", ["a"], leadingSection: true)
            cv.insertSections(IndexSet(integer: 0))
        }

        // Then — views moved without being configured again
        XCTAssertEqual(sendActions(cv, section: 1), ["old cell 1-0", "old header 1", "old footer 1"])
    }

    func test_action_sent_before_the_cell_is_visible_uses_its_index_path() throws {
        // Given — a cell that is not in the collection view's visible cells
        let cv = makeCollectionView()
        build(cv, "new", ["a", "b"])
        let presenter = try XCTUnwrap(cv.presenter)
        let cell = presenter.collectionView(cv, cellForItemAt: IndexPath(item: 1, section: 0))

        // When
        log = []
        cell.actionClosure?("tap", nil)

        // Then
        XCTAssertEqual(log, ["new cell 0-1"])
    }
}
