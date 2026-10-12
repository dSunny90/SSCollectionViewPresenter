//
//  DragDropTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2024/06/08.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

// MARK: - Mock Drag Session

private class MockDragSession: NSObject, UIDragSession {
    var localContext: Any?
    var items: [UIDragItem] = []
    var isRestrictedToDraggingApplication: Bool = false
    var allowsMoveOperation: Bool = true

    func canLoadObjects(ofClass aClass: NSItemProviderReading.Type) -> Bool {
        return false
    }

    func hasItemsConforming(toTypeIdentifiers typeIdentifiers: [String]) -> Bool {
        return false
    }

    func location(in view: UIView) -> CGPoint {
        return .zero
    }
}

// MARK: - Mock Drop Session

private class MockDropSession: NSObject, UIDropSession {
    private let _progress = Progress()

    var localDragSession: UIDragSession?
    var progressIndicatorStyle: UIDropSessionProgressIndicatorStyle = .default
    var items: [UIDragItem] = []
    var isRestrictedToDraggingApplication: Bool = false
    var allowsMoveOperation: Bool = true

    nonisolated var progress: Progress { _progress }

    func canLoadObjects(ofClass aClass: NSItemProviderReading.Type) -> Bool {
        return false
    }

    func loadObjects(
        ofClass aClass: NSItemProviderReading.Type,
        completion: @escaping ([NSItemProviderReading]) -> Void
    ) -> Progress {
        return Progress()
    }

    func hasItemsConforming(toTypeIdentifiers typeIdentifiers: [String]) -> Bool {
        return false
    }

    func location(in view: UIView) -> CGPoint {
        return .zero
    }
}

// MARK: - Mock Drop Item

private final class MockDropItem: NSObject, UICollectionViewDropItem {
    let dragItem: UIDragItem
    let sourceIndexPath: IndexPath?
    let previewSize: CGSize = .zero

    init(dragItem: UIDragItem, sourceIndexPath: IndexPath?) {
        self.dragItem = dragItem
        self.sourceIndexPath = sourceIndexPath
    }
}

// MARK: - Mock Drag Animating

private final class MockDragAnimating: NSObject, UIDragAnimating {
    func addAnimations(_ animations: @escaping () -> Void) {}
    func addCompletion(_ completion: @escaping (UIViewAnimatingPosition) -> Void) {}
}

// MARK: - Mock Drop Coordinator

/// Stands in for UIKit's drop coordinator and records every
/// `drop(_:toItemAt:)` call made by the presenter.
private final class MockDropCoordinator: NSObject, UICollectionViewDropCoordinator {
    let items: [UICollectionViewDropItem]
    let destinationIndexPath: IndexPath?
    let proposal: UICollectionViewDropProposal
    let session: UIDropSession

    private(set) var drops: [(dragItem: UIDragItem, indexPath: IndexPath)] = []

    init(items: [UICollectionViewDropItem],
         destinationIndexPath: IndexPath?,
         proposal: UICollectionViewDropProposal,
         session: UIDropSession) {
        self.items = items
        self.destinationIndexPath = destinationIndexPath
        self.proposal = proposal
        self.session = session
    }

    func drop(_ dragItem: UIDragItem, toItemAt indexPath: IndexPath) -> UIDragAnimating {
        drops.append((dragItem: dragItem, indexPath: indexPath))
        return MockDragAnimating()
    }

    func drop(_ dragItem: UIDragItem, to placeholder: UICollectionViewDropPlaceholder) -> UICollectionViewDropPlaceholderContext {
        fatalError("The presenter does not drop into placeholders")
    }

    func drop(_ dragItem: UIDragItem, intoItemAt indexPath: IndexPath, rect: CGRect) -> UIDragAnimating {
        XCTFail("The presenter does not drop into items")
        return MockDragAnimating()
    }

    func drop(_ dragItem: UIDragItem, to target: UIDragPreviewTarget) -> UIDragAnimating {
        XCTFail("The presenter does not drop to preview targets")
        return MockDragAnimating()
    }
}

// MARK: - Non-Encodable Cell

/// A cell whose state is not `Encodable`, so `toJSONString()` throws and
/// the drag item falls back to the index path description.
private final class PlainHeaderDataCell: UICollectionViewCell, SSCollectionViewCellProtocol {
    static func size(with input: TestHeaderData?, constrainedTo parentSize: CGSize?) -> CGSize? {
        return CGSize(width: 375, height: 100)
    }

    var configurer: (PlainHeaderDataCell, TestHeaderData) -> Void {
        { _, _ in }
    }
}

private let bannerTypeIdentifier = "com.sscollectionviewpresenter.tests.banner"

@MainActor
final class DragDropTests: XCTestCase {
    // MARK: - Helpers

    private func makeBannerCollectionView(
        sections: [[TestBanner]],
        dataSourceMode: SSCollectionViewPresenter.DataSourceMode = .traditional
    ) -> UICollectionView {
        let cv = makeCollectionView(dataSourceMode: dataSourceMode)
        _ = cv.ss.buildViewModel { builder in
            for banners in sections {
                builder.section {
                    builder.cells(banners, cellType: TestBannerCell.self)
                }
            }
        }
        if dataSourceMode == .diffable {
            cv.ss.applySnapshot(animated: false)
        } else {
            cv.reloadData()
        }
        attachToWindow(cv)
        return cv
    }

    private func makeBanners(_ ids: [Int]) -> [TestBanner] {
        ids.map { TestBanner(id: "\($0)", title: "Banner \($0)") }
    }

    /// Ids of the view model's items in the given section.
    private func modelIds(_ cv: UICollectionView, section: Int = 0) -> [String] {
        cv.ss.getViewModel()?[safe: section]?.items.compactMap {
            ($0.state as? TestBanner)?.id
        } ?? []
    }

    /// Titles of the cells the collection view currently shows in a section.
    private func displayedTitles(_ cv: UICollectionView, section: Int = 0) -> [String?] {
        cv.layoutIfNeeded()
        return (0..<cv.numberOfItems(inSection: section)).map {
            (cv.cellForItem(at: IndexPath(item: $0, section: section)) as? TestBannerCell)?.titleLabel.text
        }
    }

    /// Builds a local (in-app) reorder coordinator. Drag items come from the
    /// presenter's own `itemsForBeginning`, and the proposal from its
    /// `dropSessionDidUpdate`, exactly as UIKit would hand them over.
    private func makeLocalDropCoordinator(
        _ cv: UICollectionView,
        sources: [IndexPath],
        destination: IndexPath?
    ) throws -> MockDropCoordinator {
        let presenter = try XCTUnwrap(cv.presenter)
        let dragSession = MockDragSession()
        let items: [UICollectionViewDropItem] = try sources.map { source in
            let dragItem = try XCTUnwrap(
                presenter.collectionView(cv, itemsForBeginning: dragSession, at: source).first
            )
            return MockDropItem(dragItem: dragItem, sourceIndexPath: source)
        }
        let dropSession = MockDropSession()
        dropSession.localDragSession = dragSession
        let proposal = presenter.collectionView(
            cv, dropSessionDidUpdate: dropSession, withDestinationIndexPath: destination
        )
        return MockDropCoordinator(items: items,
                                   destinationIndexPath: destination,
                                   proposal: proposal,
                                   session: dropSession)
    }

    /// Builds an external (other app) drop coordinator: no source index
    /// paths and no local drag session.
    private func makeExternalDropCoordinator(
        _ cv: UICollectionView,
        providers: [NSItemProvider],
        destination: IndexPath?
    ) throws -> MockDropCoordinator {
        let presenter = try XCTUnwrap(cv.presenter)
        let items: [UICollectionViewDropItem] = providers.map {
            MockDropItem(dragItem: UIDragItem(itemProvider: $0), sourceIndexPath: nil)
        }
        let dropSession = MockDropSession()
        dropSession.localDragSession = nil
        let proposal = presenter.collectionView(
            cv, dropSessionDidUpdate: dropSession, withDestinationIndexPath: destination
        )
        return MockDropCoordinator(items: items,
                                   destinationIndexPath: destination,
                                   proposal: proposal,
                                   session: dropSession)
    }

    /// An item provider that offers a JSON-encoded banner under a custom type.
    /// A `loadDelay` makes the data arrive later, as from a slow source app.
    private func makeBannerProvider(
        _ banner: TestBanner,
        typeIdentifier: String = bannerTypeIdentifier,
        loadDelay: TimeInterval = 0
    ) throws -> NSItemProvider {
        let data = try JSONEncoder().encode(banner)
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: typeIdentifier,
                                            visibility: .all) { completion in
            if loadDelay > 0 {
                DispatchQueue.global().asyncAfter(deadline: .now() + loadDelay) {
                    completion(data, nil)
                }
            } else {
                completion(data, nil)
            }
            return nil
        }
        return provider
    }

    /// Decodes a banner payload loaded by the presenter into a cell info.
    private func bannerCellInfo(from payload: Any?) -> SSCollectionViewModel.CellInfo? {
        guard let data = payload as? Data,
              let banner = try? JSONDecoder().decode(TestBanner.self, from: data)
        else { return nil }
        return makeCellInfo(from: banner)
    }

    private func performDrop(_ cv: UICollectionView, _ coordinator: MockDropCoordinator) {
        UIView.performWithoutAnimation {
            cv.presenter?.collectionView(cv, performDropWith: coordinator)
        }
    }

    private func loadString(from provider: NSItemProvider) -> String? {
        let loaded = expectation(description: "string loaded")
        nonisolated(unsafe) var result: String?
        _ = provider.loadObject(ofClass: NSString.self) { object, _ in
            result = object as? String
            loaded.fulfill()
        }
        wait(for: [loaded], timeout: 2.0)
        return result
    }

    // MARK: - Drag Initiation (itemsForBeginning)

    func test_drag_returns_items_for_valid_index_path() {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners(5)
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(banners, cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        cv.layoutIfNeeded()
        cv.ss.setReorderEnabled(true)

        let session = MockDragSession()
        let indexPath = IndexPath(item: 2, section: 0)

        // When
        let dragItems = cv.presenter?.collectionView(cv, itemsForBeginning: session, at: indexPath)

        // Then
        XCTAssertEqual(dragItems?.count, 1, "Should return exactly one drag item")
        XCTAssertTrue(dragItems?.first?.localObject is SSCollectionViewModel.CellInfo,
                      "localObject should be CellInfo for local reorder detection")
    }

    func test_drag_returns_empty_for_out_of_bounds_index() {
        // Given
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(2), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        cv.ss.setReorderEnabled(true)

        let session = MockDragSession()

        // When — section out of bounds
        let result = cv.presenter?.collectionView(cv, itemsForBeginning: session, at: IndexPath(item: 0, section: 119)) ?? []

        // Then
        XCTAssertTrue(result.isEmpty, "Should return empty for invalid section")
    }

    func test_drag_respects_can_drag_item_block_returning_false() {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners(5)
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(banners, cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        cv.layoutIfNeeded()

        // Block all drags
        cv.ss.onCanDragItem { _ in return false }
        cv.ss.setReorderEnabled(true)

        let session = MockDragSession()

        // When
        let dragItems = cv.presenter?.collectionView(cv, itemsForBeginning: session, at: IndexPath(item: 0, section: 0)) ?? []

        // Then
        XCTAssertTrue(dragItems.isEmpty, "Should return empty when canDragItem returns false")
    }

    func test_drag_selectively_allows_specific_items() {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners(5)
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(banners, cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        cv.layoutIfNeeded()

        // Only allow dragging items at even indices
        var checkedItems: [SSCollectionViewModel.CellInfo] = []
        cv.ss.onCanDragItem { cellInfo in
            checkedItems.append(cellInfo)
            if let state = cellInfo.state as? TestBanner {
                return Int(state.id)! % 2 == 0
            }
            return false
        }
        cv.ss.setReorderEnabled(true)

        let session = MockDragSession()

        // When — item at index 0 (id "0", even) -> allowed
        let allowedResult = cv.presenter?.collectionView(cv, itemsForBeginning: session, at: IndexPath(item: 0, section: 0)) ?? []
        XCTAssertEqual(allowedResult.count, 1)

        // When — item at index 1 (id "1", odd) -> blocked
        let blockedResult = cv.presenter?.collectionView(cv, itemsForBeginning: session, at: IndexPath(item: 1, section: 0)) ?? []
        XCTAssertTrue(blockedResult.isEmpty)

        // Callback was actually invoked for both
        XCTAssertEqual(checkedItems.count, 2)
    }

    // MARK: - Drop Session Update (Move vs Copy Intent)

    func test_drop_session_returns_move_for_local_drag() {
        // Given
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        cv.ss.setReorderEnabled(true)

        let localSession = MockDragSession()
        let dropSession = MockDropSession()
        dropSession.localDragSession = localSession

        // When
        let proposal = cv.presenter?.collectionView(cv, dropSessionDidUpdate: dropSession, withDestinationIndexPath: IndexPath(item: 1, section: 0))

        // Then
        XCTAssertEqual(proposal?.operation, .move, "Local drag should propose .move")
    }

    func test_drop_session_returns_copy_for_external_drag() {
        // Given
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        cv.ss.setExternalDragDropEnabled(true)

        let dropSession = MockDropSession()
        dropSession.localDragSession = nil // no local drag = external

        // When
        let proposal = cv.presenter?.collectionView(cv, dropSessionDidUpdate: dropSession, withDestinationIndexPath: IndexPath(item: 1, section: 0))

        // Then
        XCTAssertEqual(proposal?.operation, .copy, "External drag should propose .copy")
    }

    // MARK: - Local Reorder via performDrop (Traditional)

    func test_perform_drop_moves_single_item_forward() throws {
        // Given — [0, 1, 2, 3, 4], move 1 -> index 3
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(5)])
        cv.ss.setReorderEnabled(true)
        let coordinator = try makeLocalDropCoordinator(
            cv, sources: [IndexPath(item: 1, section: 0)], destination: IndexPath(item: 3, section: 0)
        )

        // When
        performDrop(cv, coordinator)

        // Then
        XCTAssertEqual(modelIds(cv), ["0", "2", "3", "1", "4"])
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 5)
        XCTAssertEqual(displayedTitles(cv),
                       ["Banner 0", "Banner 2", "Banner 3", "Banner 1", "Banner 4"])
        XCTAssertEqual(coordinator.drops.map(\.indexPath), [IndexPath(item: 3, section: 0)])
        XCTAssertTrue(coordinator.drops.first?.dragItem === coordinator.items.first?.dragItem)
    }

    func test_perform_drop_actions_report_moved_index_paths() throws {
        // Given — [0, 1, 2] with closures that record their index path
        let cv = makeCollectionView()
        var reported: [IndexPath] = []
        cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self, actionClosure: { indexPath, _, _, _ in
                    reported.append(indexPath)
                })
            }
        }
        cv.reloadData()
        attachToWindow(cv)
        cv.ss.setReorderEnabled(true)
        let coordinator = try makeLocalDropCoordinator(
            cv, sources: [IndexPath(item: 0, section: 0)], destination: IndexPath(item: 2, section: 0)
        )

        // When — move 0 to the end, then send an action from every cell
        performDrop(cv, coordinator)
        cv.layoutIfNeeded()
        let indexPaths = (0..<3).map { IndexPath(item: $0, section: 0) }
        indexPaths.forEach { cv.cellForItem(at: $0)?.actionClosure?("tap", nil) }

        // Then
        XCTAssertEqual(reported, indexPaths)
    }

    func test_perform_drop_moves_single_item_backward() throws {
        // Given — [0, 1, 2, 3, 4], move 3 -> index 0
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(5)])
        cv.ss.setReorderEnabled(true)
        let coordinator = try makeLocalDropCoordinator(
            cv, sources: [IndexPath(item: 3, section: 0)], destination: IndexPath(item: 0, section: 0)
        )

        // When
        performDrop(cv, coordinator)

        // Then
        XCTAssertEqual(modelIds(cv), ["3", "0", "1", "2", "4"])
        XCTAssertEqual(displayedTitles(cv),
                       ["Banner 3", "Banner 0", "Banner 1", "Banner 2", "Banner 4"])
        XCTAssertEqual(coordinator.drops.map(\.indexPath), [IndexPath(item: 0, section: 0)])
    }

    func test_will_reorder_callback_receives_source_items_from_drop() throws {
        // Given
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(5)])
        cv.ss.setReorderEnabled(true)
        let movedCellInfo = try XCTUnwrap(cv.ss.item(at: IndexPath(item: 2, section: 0)))

        var receivedItems: [(indexPath: IndexPath, cellInfo: SSCollectionViewModel.CellInfo)] = []
        var modelIdsAtWillReorder: [String] = []
        cv.ss.onWillReorder { [unowned self] items in
            receivedItems = items
            modelIdsAtWillReorder = self.modelIds(cv)
        }
        let coordinator = try makeLocalDropCoordinator(
            cv, sources: [IndexPath(item: 2, section: 0)], destination: IndexPath(item: 4, section: 0)
        )

        // When
        performDrop(cv, coordinator)

        // Then — called once with the source index path, before the model changes
        XCTAssertEqual(receivedItems.count, 1)
        XCTAssertEqual(receivedItems.first?.indexPath, IndexPath(item: 2, section: 0))
        XCTAssertTrue(receivedItems.first?.cellInfo === movedCellInfo)
        XCTAssertEqual(modelIdsAtWillReorder, ["0", "1", "2", "3", "4"])
    }

    func test_did_reorder_callback_receives_destination_from_drop() throws {
        // Given — [0, 1, 2, 3, 4], move 1 -> index 3
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(5)])
        cv.ss.setReorderEnabled(true)
        let movedCellInfo = try XCTUnwrap(cv.ss.item(at: IndexPath(item: 1, section: 0)))

        var receivedItems: [(indexPath: IndexPath, cellInfo: SSCollectionViewModel.CellInfo)] = []
        var receivedDestination: IndexPath?
        var modelIdsAtDidReorder: [String] = []
        cv.ss.onDidReorder { [unowned self] items, destination in
            receivedItems = items
            receivedDestination = destination
            modelIdsAtDidReorder = self.modelIds(cv)
        }
        let coordinator = try makeLocalDropCoordinator(
            cv, sources: [IndexPath(item: 1, section: 0)], destination: IndexPath(item: 3, section: 0)
        )

        // When
        performDrop(cv, coordinator)

        // Then — called after the model changed
        XCTAssertEqual(receivedDestination, IndexPath(item: 3, section: 0))
        XCTAssertEqual(receivedItems.count, 1)
        XCTAssertEqual(receivedItems.first?.indexPath, IndexPath(item: 1, section: 0))
        XCTAssertTrue(receivedItems.first?.cellInfo === movedCellInfo)
        XCTAssertEqual(modelIdsAtDidReorder, ["0", "2", "3", "1", "4"])
    }

    func test_perform_drop_moves_multiple_items_together() throws {
        // Given — [0, 1, 2, 3, 4, 5], move 1 and 3 -> index 0
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(6)])
        cv.ss.setReorderEnabled(true)
        var willReorderPaths: [IndexPath] = []
        cv.ss.onWillReorder { items in willReorderPaths = items.map(\.indexPath) }
        let coordinator = try makeLocalDropCoordinator(
            cv,
            sources: [IndexPath(item: 1, section: 0), IndexPath(item: 3, section: 0)],
            destination: IndexPath(item: 0, section: 0)
        )

        // When
        performDrop(cv, coordinator)

        // Then — moved items keep their relative order at the destination
        XCTAssertEqual(modelIds(cv), ["1", "3", "0", "2", "4", "5"])
        XCTAssertEqual(displayedTitles(cv),
                       ["Banner 1", "Banner 3", "Banner 0", "Banner 2", "Banner 4", "Banner 5"])
        XCTAssertEqual(willReorderPaths, [IndexPath(item: 1, section: 0), IndexPath(item: 3, section: 0)])
        XCTAssertEqual(coordinator.drops.map(\.indexPath),
                       [IndexPath(item: 0, section: 0), IndexPath(item: 1, section: 0)])
        XCTAssertTrue(coordinator.drops[0].dragItem === coordinator.items[0].dragItem)
        XCTAssertTrue(coordinator.drops[1].dragItem === coordinator.items[1].dragItem)
    }

    func test_perform_drop_moves_item_across_sections() throws {
        // Given — section 0: [0, 1, 2], section 1: [10, 11, 12]
        let cv = makeBannerCollectionView(sections: [makeBanners([0, 1, 2]), makeBanners([10, 11, 12])])
        cv.ss.setReorderEnabled(true)
        var didReorderDestination: IndexPath?
        cv.ss.onDidReorder { _, destination in didReorderDestination = destination }
        let coordinator = try makeLocalDropCoordinator(
            cv, sources: [IndexPath(item: 0, section: 0)], destination: IndexPath(item: 1, section: 1)
        )

        // When
        performDrop(cv, coordinator)

        // Then
        XCTAssertEqual(modelIds(cv, section: 0), ["1", "2"])
        XCTAssertEqual(modelIds(cv, section: 1), ["10", "0", "11", "12"])
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 2)
        XCTAssertEqual(cv.numberOfItems(inSection: 1), 4)
        XCTAssertEqual(displayedTitles(cv, section: 1),
                       ["Banner 10", "Banner 0", "Banner 11", "Banner 12"])
        XCTAssertEqual(didReorderDestination, IndexPath(item: 1, section: 1))
        XCTAssertEqual(coordinator.drops.map(\.indexPath), [IndexPath(item: 1, section: 1)])
    }

    func test_perform_drop_without_destination_moves_item_to_end_of_last_section() throws {
        // Given — section 0: [0, 1, 2], section 1: [10, 11, 12], no destination
        let cv = makeBannerCollectionView(sections: [makeBanners([0, 1, 2]), makeBanners([10, 11, 12])])
        cv.ss.setReorderEnabled(true)
        var didReorderDestination: IndexPath?
        cv.ss.onDidReorder { _, destination in didReorderDestination = destination }
        let coordinator = try makeLocalDropCoordinator(
            cv, sources: [IndexPath(item: 1, section: 1)], destination: nil
        )

        // When
        performDrop(cv, coordinator)

        // Then — appended after the last item of the last section
        XCTAssertEqual(modelIds(cv, section: 0), ["0", "1", "2"])
        XCTAssertEqual(modelIds(cv, section: 1), ["10", "12", "11"])
        XCTAssertEqual(displayedTitles(cv, section: 1), ["Banner 10", "Banner 12", "Banner 11"])
        XCTAssertEqual(didReorderDestination, IndexPath(item: 3, section: 1),
                       "The fallback destination is computed before the source is removed")
        XCTAssertEqual(coordinator.drops.map(\.indexPath), [IndexPath(item: 2, section: 1)],
                       "The item is clamped to the end of the section after removal")
    }

    func test_perform_drop_ignores_local_items_without_cell_info() throws {
        // Given — a move whose drag item carries no CellInfo
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(4)])
        cv.ss.setReorderEnabled(true)
        let presenter = try XCTUnwrap(cv.presenter)
        let dropSession = MockDropSession()
        dropSession.localDragSession = MockDragSession()
        let foreignItem = UIDragItem(itemProvider: NSItemProvider(object: "foreign" as NSString))
        let coordinator = MockDropCoordinator(
            items: [MockDropItem(dragItem: foreignItem, sourceIndexPath: IndexPath(item: 0, section: 0))],
            destinationIndexPath: IndexPath(item: 2, section: 0),
            proposal: presenter.collectionView(cv, dropSessionDidUpdate: dropSession,
                                               withDestinationIndexPath: IndexPath(item: 2, section: 0)),
            session: dropSession
        )

        // When
        performDrop(cv, coordinator)

        // Then
        XCTAssertEqual(modelIds(cv), ["0", "1", "2", "3"])
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 4)
        XCTAssertTrue(coordinator.drops.isEmpty)
    }

    // MARK: - Local Reorder via performDrop (Diffable)

    @available(iOS 14.0, *)
    func test_diffable_perform_drop_skips_local_reorder() throws {
        // Given — the diffable data source reorders by itself
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(5)], dataSourceMode: .diffable)
        cv.ss.setReorderEnabled(true)
        var willReorderCalled = false
        var didReorderCalled = false
        cv.ss.onWillReorder { _ in willReorderCalled = true }
        cv.ss.onDidReorder { _, _ in didReorderCalled = true }
        let coordinator = try makeLocalDropCoordinator(
            cv, sources: [IndexPath(item: 0, section: 0)], destination: IndexPath(item: 3, section: 0)
        )

        // When
        performDrop(cv, coordinator)
        drainMainQueue()

        // Then
        XCTAssertEqual(modelIds(cv), ["0", "1", "2", "3", "4"])
        XCTAssertEqual(displayedTitles(cv),
                       ["Banner 0", "Banner 1", "Banner 2", "Banner 3", "Banner 4"])
        XCTAssertTrue(coordinator.drops.isEmpty)
        XCTAssertFalse(willReorderCalled)
        XCTAssertFalse(didReorderCalled)
    }

    @available(iOS 14.0, *)
    func test_diffable_perform_drop_still_handles_external_drop() throws {
        // Given
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(3)], dataSourceMode: .diffable)
        cv.ss.setExternalDragDropEnabled(true)
        cv.ss.setAcceptedExternalDropTypeIdentifiers([bannerTypeIdentifier])
        let handled = expectation(description: "external drop handled")
        cv.ss.onExternalDrop { [unowned self] payload, _ in
            defer { handled.fulfill() }
            return self.bannerCellInfo(from: payload)
        }
        let coordinator = try makeExternalDropCoordinator(
            cv,
            providers: [try makeBannerProvider(TestBanner(id: "ext", title: "External"))],
            destination: IndexPath(item: 1, section: 0)
        )

        // When
        performDrop(cv, coordinator)
        wait(for: [handled], timeout: 2.0)
        drainMainQueue()

        // Then
        XCTAssertEqual(modelIds(cv), ["0", "ext", "1", "2"])
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 4)
        XCTAssertEqual(coordinator.drops.map(\.indexPath), [IndexPath(item: 1, section: 0)])
    }

    // MARK: - External Drop via performDrop

    func test_external_drop_inserts_handler_cell_at_destination() throws {
        // Given
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(3)])
        cv.ss.setExternalDragDropEnabled(true)
        cv.ss.setAcceptedExternalDropTypeIdentifiers(["public.png", bannerTypeIdentifier])

        var receivedBanner: TestBanner?
        var receivedIndexPath: IndexPath?
        let handled = expectation(description: "external drop handled")
        cv.ss.onExternalDrop { [unowned self] payload, indexPath in
            defer { handled.fulfill() }
            receivedIndexPath = indexPath
            let cellInfo = self.bannerCellInfo(from: payload)
            receivedBanner = cellInfo?.state as? TestBanner
            return cellInfo
        }
        let coordinator = try makeExternalDropCoordinator(
            cv,
            providers: [try makeBannerProvider(TestBanner(id: "ext", title: "External"))],
            destination: IndexPath(item: 2, section: 0)
        )

        // When
        performDrop(cv, coordinator)
        wait(for: [handled], timeout: 2.0)
        drainMainQueue()

        // Then
        XCTAssertEqual(coordinator.proposal.operation, .copy)
        XCTAssertEqual(receivedBanner?.id, "ext")
        XCTAssertEqual(receivedIndexPath, IndexPath(item: 2, section: 0))
        XCTAssertEqual(modelIds(cv), ["0", "1", "ext", "2"])
        XCTAssertEqual(displayedTitles(cv), ["Banner 0", "Banner 1", "External", "Banner 2"])
        XCTAssertEqual(coordinator.drops.map(\.indexPath), [IndexPath(item: 2, section: 0)])
        XCTAssertTrue(coordinator.drops.first?.dragItem === coordinator.items.first?.dragItem)
    }

    func test_external_drop_without_destination_appends_to_last_section() throws {
        // Given
        let cv = makeBannerCollectionView(sections: [makeBanners([0, 1]), makeBanners([10, 11])])
        cv.ss.setExternalDragDropEnabled(true)
        cv.ss.setAcceptedExternalDropTypeIdentifiers([bannerTypeIdentifier])
        var receivedIndexPath: IndexPath?
        let handled = expectation(description: "external drop handled")
        cv.ss.onExternalDrop { [unowned self] payload, indexPath in
            defer { handled.fulfill() }
            receivedIndexPath = indexPath
            return self.bannerCellInfo(from: payload)
        }
        let coordinator = try makeExternalDropCoordinator(
            cv,
            providers: [try makeBannerProvider(TestBanner(id: "ext", title: "External"))],
            destination: nil
        )

        // When
        performDrop(cv, coordinator)
        wait(for: [handled], timeout: 2.0)
        drainMainQueue()

        // Then
        XCTAssertEqual(receivedIndexPath, IndexPath(item: 2, section: 1))
        XCTAssertEqual(modelIds(cv, section: 0), ["0", "1"])
        XCTAssertEqual(modelIds(cv, section: 1), ["10", "11", "ext"])
        XCTAssertEqual(cv.numberOfItems(inSection: 1), 3)
    }

    func test_external_drop_handler_returning_nil_inserts_nothing() throws {
        // Given
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(3)])
        cv.ss.setExternalDragDropEnabled(true)
        cv.ss.setAcceptedExternalDropTypeIdentifiers([bannerTypeIdentifier])
        let handled = expectation(description: "external drop handled")
        cv.ss.onExternalDrop { _, _ in
            handled.fulfill()
            return nil
        }
        let coordinator = try makeExternalDropCoordinator(
            cv,
            providers: [try makeBannerProvider(TestBanner(id: "ext", title: "External"))],
            destination: IndexPath(item: 0, section: 0)
        )

        // When
        performDrop(cv, coordinator)
        wait(for: [handled], timeout: 2.0)
        drainMainQueue()

        // Then
        XCTAssertEqual(modelIds(cv), ["0", "1", "2"])
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 3)
        XCTAssertTrue(coordinator.drops.isEmpty)
    }

    func test_external_drop_ignores_items_of_unaccepted_type() throws {
        // Given — the item only offers PNG data, which is neither accepted
        // nor loadable as plain text
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(3)])
        cv.ss.setExternalDragDropEnabled(true)
        cv.ss.setAcceptedExternalDropTypeIdentifiers([bannerTypeIdentifier])
        var handlerCalled = false
        cv.ss.onExternalDrop { _, _ in
            handlerCalled = true
            return makeCellInfo(from: TestBanner(id: "ext", title: "External"))
        }
        let pngProvider = try makeBannerProvider(TestBanner(id: "png", title: "PNG"),
                                                 typeIdentifier: "public.png")
        let coordinator = try makeExternalDropCoordinator(
            cv, providers: [pngProvider], destination: IndexPath(item: 0, section: 0)
        )

        // When
        performDrop(cv, coordinator)
        drainMainQueue()

        // Then
        XCTAssertFalse(handlerCalled)
        XCTAssertEqual(modelIds(cv), ["0", "1", "2"])
        XCTAssertTrue(coordinator.drops.isEmpty)
    }

    func test_external_drop_loads_plain_text_when_no_type_identifiers_are_set() throws {
        // Given — no accepted identifiers: plain text is loaded as a String
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(2)])
        cv.ss.setExternalDragDropEnabled(true)
        var receivedPayload: Any?
        let handled = expectation(description: "external drop handled")
        cv.ss.onExternalDrop { payload, _ in
            defer { handled.fulfill() }
            receivedPayload = payload
            guard let text = payload as? String else { return nil }
            return makeCellInfo(from: TestBanner(id: text, title: text))
        }
        let coordinator = try makeExternalDropCoordinator(
            cv,
            providers: [NSItemProvider(object: "dropped" as NSString)],
            destination: IndexPath(item: 1, section: 0)
        )

        // When
        performDrop(cv, coordinator)
        wait(for: [handled], timeout: 2.0)
        drainMainQueue()

        // Then
        XCTAssertEqual(receivedPayload as? String, "dropped")
        XCTAssertEqual(modelIds(cv), ["0", "dropped", "1"])
        XCTAssertEqual(cv.numberOfItems(inSection: 0), 3)
    }

    func test_external_drop_inserts_multiple_items_contiguously() throws {
        // Given
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(3)])
        cv.ss.setExternalDragDropEnabled(true)
        cv.ss.setAcceptedExternalDropTypeIdentifiers([bannerTypeIdentifier])
        var receivedIndexPaths: [IndexPath] = []
        let handled = expectation(description: "external drop handled")
        handled.expectedFulfillmentCount = 2
        cv.ss.onExternalDrop { [unowned self] payload, indexPath in
            defer { handled.fulfill() }
            receivedIndexPaths.append(indexPath)
            return self.bannerCellInfo(from: payload)
        }
        // The first item loads last, so load order differs from drop order.
        let coordinator = try makeExternalDropCoordinator(
            cv,
            providers: [
                try makeBannerProvider(TestBanner(id: "a", title: "A"), loadDelay: 0.2),
                try makeBannerProvider(TestBanner(id: "b", title: "B"))
            ],
            destination: IndexPath(item: 1, section: 0)
        )

        // When
        performDrop(cv, coordinator)
        wait(for: [handled], timeout: 2.0)
        drainMainQueue()

        // Then — both land at the destination in drop order
        XCTAssertEqual(modelIds(cv), ["0", "a", "b", "1", "2"])
        XCTAssertEqual(displayedTitles(cv), ["Banner 0", "A", "B", "Banner 1", "Banner 2"])
        XCTAssertEqual(receivedIndexPaths, [IndexPath(item: 1, section: 0), IndexPath(item: 2, section: 0)])
        // Each drop animation is paired with its own drag item
        XCTAssertEqual(coordinator.drops.count, 2)
        XCTAssertTrue(coordinator.drops[0].dragItem === coordinator.items[0].dragItem)
        XCTAssertEqual(coordinator.drops[0].indexPath, IndexPath(item: 1, section: 0))
        XCTAssertTrue(coordinator.drops[1].dragItem === coordinator.items[1].dragItem)
        XCTAssertEqual(coordinator.drops[1].indexPath, IndexPath(item: 2, section: 0))
    }

    func test_external_drop_rejected_item_does_not_shift_later_items() throws {
        // Given — three dropped items; the handler rejects the middle one
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(2)])
        cv.ss.setExternalDragDropEnabled(true)
        cv.ss.setAcceptedExternalDropTypeIdentifiers([bannerTypeIdentifier])
        var received: [String] = []
        let handled = expectation(description: "external drop handled")
        handled.expectedFulfillmentCount = 3
        cv.ss.onExternalDrop { [unowned self] payload, indexPath in
            defer { handled.fulfill() }
            guard let cellInfo = self.bannerCellInfo(from: payload),
                  let id = (cellInfo.state as? TestBanner)?.id else { return nil }
            received.append("\(id)@\(indexPath.item)")
            return id == "reject" ? nil : cellInfo
        }
        let coordinator = try makeExternalDropCoordinator(
            cv,
            providers: [
                try makeBannerProvider(TestBanner(id: "a", title: "A")),
                try makeBannerProvider(TestBanner(id: "reject", title: "R")),
                try makeBannerProvider(TestBanner(id: "c", title: "C"))
            ],
            destination: IndexPath(item: 1, section: 0)
        )

        // When
        performDrop(cv, coordinator)
        wait(for: [handled], timeout: 2.0)
        drainMainQueue()

        // Then — "c" is told the index it is really inserted at
        XCTAssertEqual(received, ["a@1", "reject@2", "c@2"])
        XCTAssertEqual(modelIds(cv), ["0", "a", "c", "1"])
        // Only accepted items get a drop animation, at their own index
        XCTAssertEqual(coordinator.drops.count, 2)
        XCTAssertTrue(coordinator.drops[0].dragItem === coordinator.items[0].dragItem)
        XCTAssertEqual(coordinator.drops[0].indexPath, IndexPath(item: 1, section: 0))
        XCTAssertTrue(coordinator.drops[1].dragItem === coordinator.items[2].dragItem)
        XCTAssertEqual(coordinator.drops[1].indexPath, IndexPath(item: 2, section: 0))
    }

    func test_external_drop_ignores_plain_text_when_accepted_types_do_not_match() throws {
        // Given — only banners are accepted, and the item is plain text
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(2)])
        cv.ss.setExternalDragDropEnabled(true)
        cv.ss.setAcceptedExternalDropTypeIdentifiers([bannerTypeIdentifier])
        var handlerCalled = false
        cv.ss.onExternalDrop { payload, _ in
            handlerCalled = true
            guard let text = payload as? String else { return nil }
            return makeCellInfo(from: TestBanner(id: text, title: text))
        }
        let coordinator = try makeExternalDropCoordinator(
            cv,
            providers: [NSItemProvider(object: "text" as NSString)],
            destination: IndexPath(item: 0, section: 0)
        )

        // When
        performDrop(cv, coordinator)
        drainMainQueue()
        drainMainQueue()

        // Then
        XCTAssertFalse(handlerCalled)
        XCTAssertEqual(modelIds(cv), ["0", "1"])
        XCTAssertTrue(coordinator.drops.isEmpty)
    }

    func test_external_drop_skips_items_that_fail_to_load() throws {
        // Given — one provider fails, one succeeds
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(2)])
        cv.ss.setExternalDragDropEnabled(true)
        cv.ss.setAcceptedExternalDropTypeIdentifiers([bannerTypeIdentifier])
        let failingProvider = NSItemProvider()
        failingProvider.registerDataRepresentation(forTypeIdentifier: bannerTypeIdentifier,
                                                   visibility: .all) { completion in
            completion(nil, NSError(domain: "DragDropTests", code: 1))
            return nil
        }
        var handlerCallCount = 0
        let handled = expectation(description: "external drop handled")
        cv.ss.onExternalDrop { [unowned self] payload, _ in
            defer { handled.fulfill() }
            handlerCallCount += 1
            return self.bannerCellInfo(from: payload)
        }
        let coordinator = try makeExternalDropCoordinator(
            cv,
            providers: [failingProvider, try makeBannerProvider(TestBanner(id: "ok", title: "OK"))],
            destination: IndexPath(item: 0, section: 0)
        )

        // When
        performDrop(cv, coordinator)
        wait(for: [handled], timeout: 2.0)
        drainMainQueue()

        // Then — only the loaded item reaches the handler and the view model
        XCTAssertEqual(handlerCallCount, 1)
        XCTAssertEqual(modelIds(cv), ["ok", "0", "1"])
        XCTAssertEqual(coordinator.drops.count, 1)
        XCTAssertTrue(coordinator.drops.first?.dragItem === coordinator.items[1].dragItem)
    }

    func test_external_drop_without_handler_does_nothing() throws {
        // Given — no onExternalDrop handler
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(2)])
        cv.ss.setExternalDragDropEnabled(true)
        cv.ss.setAcceptedExternalDropTypeIdentifiers([bannerTypeIdentifier])
        let coordinator = try makeExternalDropCoordinator(
            cv,
            providers: [try makeBannerProvider(TestBanner(id: "ext", title: "External"))],
            destination: IndexPath(item: 0, section: 0)
        )

        // When
        performDrop(cv, coordinator)
        drainMainQueue()

        // Then
        XCTAssertEqual(modelIds(cv), ["0", "1"])
        XCTAssertTrue(coordinator.drops.isEmpty)
    }

    func test_external_drop_to_missing_section_inserts_nothing() throws {
        // Given — destination section does not exist
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(2)])
        cv.ss.setExternalDragDropEnabled(true)
        cv.ss.setAcceptedExternalDropTypeIdentifiers([bannerTypeIdentifier])
        var handlerCalled = false
        cv.ss.onExternalDrop { [unowned self] payload, _ in
            handlerCalled = true
            return self.bannerCellInfo(from: payload)
        }
        let loaded = expectation(description: "payload loaded")
        let provider = NSItemProvider()
        let data = try JSONEncoder().encode(TestBanner(id: "ext", title: "External"))
        provider.registerDataRepresentation(forTypeIdentifier: bannerTypeIdentifier,
                                            visibility: .all) { completion in
            completion(data, nil)
            loaded.fulfill()
            return nil
        }
        let coordinator = try makeExternalDropCoordinator(
            cv, providers: [provider], destination: IndexPath(item: 0, section: 5)
        )

        // When
        performDrop(cv, coordinator)
        wait(for: [loaded], timeout: 2.0)
        drainMainQueue()
        drainMainQueue()

        // Then
        XCTAssertFalse(handlerCalled)
        XCTAssertEqual(modelIds(cv), ["0", "1"])
        XCTAssertTrue(coordinator.drops.isEmpty)
    }

    // MARK: - Drag Item Provider

    func test_drag_item_provider_block_supplies_item_provider() throws {
        // Given — the cell must be visible for the provider block to be asked
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(3)])
        cv.ss.setReorderEnabled(true)
        let customProvider = NSItemProvider(object: "custom" as NSString)
        var receivedCell: UICollectionViewCell?
        var receivedCellInfo: SSCollectionViewModel.CellInfo?
        cv.ss.setDragItemProvider { cell, cellInfo in
            receivedCell = cell
            receivedCellInfo = cellInfo
            return customProvider
        }
        let indexPath = IndexPath(item: 1, section: 0)

        // When
        let dragItems = cv.presenter?.collectionView(cv, itemsForBeginning: MockDragSession(), at: indexPath) ?? []

        // Then
        let dragItem = try XCTUnwrap(dragItems.first)
        XCTAssertTrue(dragItem.itemProvider === customProvider)
        XCTAssertTrue(dragItem.localObject as? SSCollectionViewModel.CellInfo === cv.ss.item(at: indexPath))
        XCTAssertTrue(receivedCell === cv.cellForItem(at: indexPath))
        XCTAssertTrue(receivedCellInfo === cv.ss.item(at: indexPath))
    }

    func test_drag_item_provider_returning_nil_falls_back_to_json() throws {
        // Given
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(3)])
        cv.ss.setReorderEnabled(true)
        var providerAsked = false
        cv.ss.setDragItemProvider { _, _ in
            providerAsked = true
            return nil
        }
        let cellInfo = try XCTUnwrap(cv.ss.item(at: IndexPath(item: 0, section: 0)))

        // When
        let dragItems = cv.presenter?.collectionView(cv, itemsForBeginning: MockDragSession(),
                                                     at: IndexPath(item: 0, section: 0)) ?? []

        // Then
        let dragItem = try XCTUnwrap(dragItems.first)
        XCTAssertTrue(providerAsked)
        // Compare parsed JSON: JSONEncoder does not guarantee key order.
        let loaded = try XCTUnwrap(loadString(from: dragItem.itemProvider))
        let expected = try cellInfo.toJSONString()
        let loadedObject = try JSONSerialization.jsonObject(with: Data(loaded.utf8)) as? NSDictionary
        let expectedObject = try JSONSerialization.jsonObject(with: Data(expected.utf8)) as? NSDictionary
        XCTAssertNotNil(loadedObject)
        XCTAssertEqual(loadedObject, expectedObject)
        XCTAssertEqual((loadedObject?["state"] as? NSDictionary)?["id"] as? String, "0")
    }

    func test_drag_item_falls_back_to_index_path_for_non_encodable_state() throws {
        // Given — a cell whose state cannot be encoded to JSON
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells([TestHeaderData(title: "A"), TestHeaderData(title: "B")],
                              cellType: PlainHeaderDataCell.self)
            }
        }
        cv.reloadData()
        cv.ss.setReorderEnabled(true)
        let indexPath = IndexPath(item: 1, section: 0)

        // When
        let dragItems = cv.presenter?.collectionView(cv, itemsForBeginning: MockDragSession(), at: indexPath) ?? []

        // Then
        let dragItem = try XCTUnwrap(dragItems.first)
        XCTAssertEqual(loadString(from: dragItem.itemProvider), "\(indexPath)")
    }

    func test_drag_item_provider_payload_is_accepted_by_external_drop() throws {
        // Given — drag out of one collection view, drop into another
        let source = makeBannerCollectionView(sections: [makeSampleBanners(3)])
        source.ss.setReorderEnabled(true)
        source.ss.setExternalDragDropEnabled(true)
        source.ss.setDragItemProvider { [unowned self] _, cellInfo in
            guard let banner = cellInfo.state as? TestBanner else { return nil }
            return try? self.makeBannerProvider(banner)
        }

        let target = makeBannerCollectionView(sections: [makeBanners([10, 11])])
        target.ss.setExternalDragDropEnabled(true)
        target.ss.setAcceptedExternalDropTypeIdentifiers([bannerTypeIdentifier])
        let handled = expectation(description: "external drop handled")
        target.ss.onExternalDrop { [unowned self] payload, _ in
            defer { handled.fulfill() }
            return self.bannerCellInfo(from: payload)
        }

        let dragItem = try XCTUnwrap(
            source.presenter?.collectionView(source, itemsForBeginning: MockDragSession(),
                                             at: IndexPath(item: 2, section: 0)).first
        )
        let coordinator = try makeExternalDropCoordinator(
            target, providers: [dragItem.itemProvider], destination: IndexPath(item: 1, section: 0)
        )

        // When
        performDrop(target, coordinator)
        wait(for: [handled], timeout: 2.0)
        drainMainQueue()

        // Then
        XCTAssertEqual(modelIds(target), ["10", "2", "11"])
        XCTAssertEqual(displayedTitles(target), ["Banner 10", "Banner 2", "Banner 11"])
        XCTAssertEqual(modelIds(source), ["0", "1", "2"], "An external copy leaves the source untouched")
    }

    // MARK: - Drag Preview

    func test_drag_preview_parameters_callback_invoked() {
        // Given
        let cv = makeCollectionView()
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(3), cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        cv.ss.setReorderEnabled(true)

        var receivedIndexPath: IndexPath?
        let expectedParams = UIDragPreviewParameters()
        expectedParams.backgroundColor = .blue
        cv.ss.onDragPreviewParameters { indexPath in
            receivedIndexPath = indexPath
            return expectedParams
        }

        // When
        let result = cv.presenter?.collectionView(cv, dragPreviewParametersForItemAt: IndexPath(item: 1, section: 0))

        // Then
        XCTAssertEqual(receivedIndexPath, IndexPath(item: 1, section: 0))
        XCTAssertEqual(result?.backgroundColor, .blue)
    }

    func test_drag_preview_provider_sets_custom_preview_on_drag_item() {
        // Given
        let cv = makeCollectionView()
        let banners = makeSampleBanners(3)
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(banners, cellType: TestBannerCell.self)
            }
        }
        cv.reloadData()
        cv.layoutIfNeeded()

        let customView = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        cv.ss.setDragPreviewProvider { _ in return customView }
        cv.ss.setReorderEnabled(true)

        let session = MockDragSession()

        // When
        let dragItems = cv.presenter?.collectionView(cv, itemsForBeginning: session, at: IndexPath(item: 0, section: 0)) ?? []

        // Then — previewProvider should be set (non-nil)
        XCTAssertEqual(dragItems.count, 1)
        XCTAssertNotNil(dragItems.first?.previewProvider,
                        "Drag item should have a custom preview provider when dragPreviewProviderBlock is set")
    }

    func test_drag_preview_provider_closure_wraps_custom_view() throws {
        // Given
        let cv = makeBannerCollectionView(sections: [makeSampleBanners(3)])
        let customView = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        cv.ss.setDragPreviewProvider { _ in return customView }
        cv.ss.setReorderEnabled(true)

        // When
        let dragItems = cv.presenter?.collectionView(cv, itemsForBeginning: MockDragSession(),
                                                     at: IndexPath(item: 0, section: 0)) ?? []
        let previewProvider = try XCTUnwrap(dragItems.first?.previewProvider)
        let preview = previewProvider()

        // Then
        XCTAssertTrue(preview?.view === customView)
    }

    // MARK: - Reorder with Diffable Data Source (iOS 14+)

    @available(iOS 14.0, *)
    func test_diffable_reorder_configures_drag_interaction() {
        // Given
        let cv = makeCollectionView(dataSourceMode: .diffable)
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(7), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)

        // When
        cv.ss.setReorderEnabled(true)

        // Then — drag interaction should be enabled and delegates set
        XCTAssertTrue(cv.dragInteractionEnabled)
        XCTAssertNotNil(cv.dragDelegate)
        XCTAssertNotNil(cv.dropDelegate)
    }

    @available(iOS 14.0, *)
    func test_diffable_reorder_still_produces_drag_items() {
        // Given — diffable mode hands local reordering to the data source,
        // but drag initiation still goes through the presenter
        let cv = makeCollectionView(dataSourceMode: .diffable)
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.cells(makeSampleBanners(), cellType: TestBannerCell.self)
            }
        }
        cv.ss.applySnapshot(animated: false)
        cv.ss.setReorderEnabled(true)

        // When
        let session = MockDragSession()
        let dragItems = cv.presenter?.collectionView(cv, itemsForBeginning: session, at: IndexPath(item: 0, section: 0)) ?? []

        // Then
        XCTAssertEqual(dragItems.count, 1)
    }

    // MARK: - Combined Enable/Disable States

    func test_enable_reorder_then_disable_cleans_up_delegates() {
        // Given
        let cv = makeCollectionView()
        cv.ss.setReorderEnabled(true)
        XCTAssertTrue(cv.dragInteractionEnabled)
        XCTAssertNotNil(cv.dragDelegate)

        // When
        cv.ss.setReorderEnabled(false)

        // Then
        XCTAssertFalse(cv.dragInteractionEnabled)
        XCTAssertNil(cv.dragDelegate)
        XCTAssertNil(cv.dropDelegate)
    }

    func test_disable_reorder_keeps_external_drop_active() {
        // Given
        let cv = makeCollectionView()
        cv.ss.setReorderEnabled(true)
        cv.ss.setExternalDragDropEnabled(true)

        // When
        cv.ss.setReorderEnabled(false)

        // Then — external drop still active, drag interaction still on
        XCTAssertTrue(cv.dragInteractionEnabled)
        XCTAssertNotNil(cv.dragDelegate)
        XCTAssertTrue(cv.presenter?.isExternalDragDropEnabled ?? false)
    }

    func test_disable_both_reorder_and_external_drop() {
        // Given
        let cv = makeCollectionView()
        cv.ss.setReorderEnabled(true)
        cv.ss.setExternalDragDropEnabled(true)
        XCTAssertTrue(cv.dragInteractionEnabled)

        // When
        cv.ss.setReorderEnabled(false)
        cv.ss.setExternalDragDropEnabled(false)

        // Then
        XCTAssertFalse(cv.dragInteractionEnabled)
        XCTAssertNil(cv.dragDelegate)
        XCTAssertNil(cv.dropDelegate)
    }
}
