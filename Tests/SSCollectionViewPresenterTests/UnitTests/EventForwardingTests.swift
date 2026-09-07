//
//  EventForwardingTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2026/09/07.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

@MainActor
final class EventForwardingTests: XCTestCase {
    // MARK: - Traditional Data Source

    func test_traditional_cell_event_reaches_action_handler() throws {
        // Given
        let handler = ForwardedActionRecorder()
        let cv = makeForwardingCollectionView(handler: handler, dataSourceMode: .traditional)

        // When
        let cell = try XCTUnwrap(cv.cellForItem(at: IndexPath(item: 1, section: 0)) as? ForwardingCell)
        tap(cell.button)

        // Then — the action carries the cell's bound state
        XCTAssertEqual(handler.actions, [.cellTapped("1")])
    }

    func test_traditional_header_and_footer_events_reach_action_handler() throws {
        // Given
        let handler = ForwardedActionRecorder()
        let cv = makeForwardingCollectionView(handler: handler, dataSourceMode: .traditional)

        // When
        let header = try XCTUnwrap(supplementaryView(cv, kind: UICollectionView.elementKindSectionHeader))
        let footer = try XCTUnwrap(supplementaryView(cv, kind: UICollectionView.elementKindSectionFooter))
        tap(header.button)
        tap(footer.button)

        // Then
        XCTAssertEqual(handler.actions, [.supplementaryTapped("Top"), .supplementaryTapped("Bottom")])
    }

    func test_traditional_reload_does_not_duplicate_forwarded_actions() throws {
        // Given — cells are configured (and the handler attached) again on every reload
        let handler = ForwardedActionRecorder()
        let cv = makeForwardingCollectionView(handler: handler, dataSourceMode: .traditional)
        cv.reloadData()
        cv.layoutIfNeeded()
        cv.reloadData()
        cv.layoutIfNeeded()

        // When
        let cell = try XCTUnwrap(cv.cellForItem(at: IndexPath(item: 0, section: 0)) as? ForwardingCell)
        tap(cell.button)

        // Then
        XCTAssertEqual(handler.actions, [.cellTapped("0")], "Each event should be forwarded exactly once")
    }

    // MARK: - Diffable Data Source

    func test_diffable_cell_event_reaches_action_handler() throws {
        // Given
        let handler = ForwardedActionRecorder()
        let cv = makeForwardingCollectionView(handler: handler, dataSourceMode: .diffable)

        // When
        let cell = try XCTUnwrap(cv.cellForItem(at: IndexPath(item: 2, section: 0)) as? ForwardingCell)
        tap(cell.button)

        // Then
        XCTAssertEqual(handler.actions, [.cellTapped("2")])
    }

    func test_diffable_header_and_footer_events_reach_action_handler() throws {
        // Given
        let handler = ForwardedActionRecorder()
        let cv = makeForwardingCollectionView(handler: handler, dataSourceMode: .diffable)

        // When
        let header = try XCTUnwrap(supplementaryView(cv, kind: UICollectionView.elementKindSectionHeader))
        let footer = try XCTUnwrap(supplementaryView(cv, kind: UICollectionView.elementKindSectionFooter))
        tap(header.button)
        tap(footer.button)

        // Then
        XCTAssertEqual(handler.actions, [.supplementaryTapped("Top"), .supplementaryTapped("Bottom")])
    }

    // MARK: - Helpers

    /// Builds a laid-out collection view with one section: a forwarding header,
    /// a forwarding footer and 3 forwarding cells.
    private func makeForwardingCollectionView(
        handler: ForwardedActionRecorder,
        dataSourceMode: SSCollectionViewPresenter.DataSourceMode
    ) -> UICollectionView {
        let cv = UICollectionView(
            frame: CGRect(x: 0, y: 0, width: 375, height: 667),
            collectionViewLayout: UICollectionViewFlowLayout()
        )
        cv.ss.setupPresenter(layoutKind: .flow, actionHandler: handler, dataSourceMode: dataSourceMode)
        _ = cv.ss.buildViewModel { builder in
            builder.section {
                builder.header(TestHeaderData(title: "Top"), viewType: ForwardingHeaderView.self)
                builder.footer(TestHeaderData(title: "Bottom"), viewType: ForwardingHeaderView.self)
                builder.cells(makeSampleBanners(3), cellType: ForwardingCell.self)
            }
        }
        switch dataSourceMode {
        case .traditional:
            cv.reloadData()
        case .diffable:
            cv.ss.applySnapshot(animated: false)
        }
        attachToWindow(cv)
        return cv
    }

    private func supplementaryView(_ cv: UICollectionView, kind: String) -> ForwardingHeaderView? {
        cv.supplementaryView(forElementKind: kind, at: IndexPath(item: 0, section: 0)) as? ForwardingHeaderView
    }

    /// Delivers `.touchUpInside` to every target-action registered on the control.
    ///
    /// `UIControl.sendActions(for:)` routes through `UIApplication.shared`,
    /// which does not exist in this host-less test bundle, so the registered
    /// target-actions are invoked directly, the way UIKit would dispatch them.
    private func tap(_ control: UIControl) {
        for case let target as NSObject in control.allTargets.map(\.base) {
            for action in control.actions(forTarget: target, forControlEvent: .touchUpInside) ?? [] {
                _ = target.perform(NSSelectorFromString(action), with: control)
            }
        }
    }
}

// MARK: - Test Doubles

private enum ForwardedAction: Equatable {
    case cellTapped(String)
    case supplementaryTapped(String)
}

/// Collects the actions forwarded through the presenter's action handler.
private final class ForwardedActionRecorder: ActionHandlingProvider {
    private(set) var actions: [ForwardedAction] = []

    func handle(action: ForwardedAction) {
        actions.append(action)
    }
}

/// A cell that forwards its button tap as `.cellTapped(<banner id>)`.
private final class ForwardingCell: UICollectionViewCell, SSCollectionViewCellProtocol, EventForwardingProvider {
    let button = UIButton(type: .system)

    static func size(with input: TestBanner?, constrainedTo parentSize: CGSize?) -> CGSize? {
        CGSize(width: 375, height: 100)
    }

    var configurer: (ForwardingCell, TestBanner) -> Void {
        { view, model in
            view.button.setTitle(model.title, for: .normal)
        }
    }

    var eventForwarder: EventForwardable {
        SenderGroup {
            EventForwarder(button) { _, ctx in
                ctx.control(.touchUpInside) { (state: TestBanner) in
                    [ForwardedAction.cellTapped(state.id)]
                }
            }
        }
    }
}

/// A header/footer that forwards its button tap as `.supplementaryTapped(<title>)`.
private final class ForwardingHeaderView: UICollectionReusableView, SSCollectionReusableViewProtocol, EventForwardingProvider {
    let button = UIButton(type: .system)

    static func size(with input: TestHeaderData?, constrainedTo parentSize: CGSize?) -> CGSize? {
        CGSize(width: parentSize?.width ?? 375, height: 50)
    }

    var configurer: (ForwardingHeaderView, TestHeaderData) -> Void {
        { view, model in
            view.button.setTitle(model.title, for: .normal)
        }
    }

    var eventForwarder: EventForwardable {
        SenderGroup {
            EventForwarder(button) { _, ctx in
                ctx.control(.touchUpInside) { (state: TestHeaderData) in
                    [ForwardedAction.supplementaryTapped(state.title)]
                }
            }
        }
    }
}
