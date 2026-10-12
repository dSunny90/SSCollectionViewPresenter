//
//  NibReuseIdentifierTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2026/10/12.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

// MARK: - Views Loaded From Nibs

class NibTitleCell: UICollectionViewCell {
    @IBOutlet weak var titleLabel: UILabel!
}

/// The nib's reuse identifier is "custom_cell_id".
final class NibOtherIdentifierCell: NibTitleCell, SSCollectionViewCellProtocol {
    static func size(with input: TestBanner?, constrainedTo parentSize: CGSize?) -> CGSize? {
        CGSize(width: 100, height: 50)
    }
    var configurer: (NibOtherIdentifierCell, TestBanner) -> Void { { $0.titleLabel.text = $1.title } }
}

/// The nib has no reuse identifier.
final class NibNoIdentifierCell: NibTitleCell, SSCollectionViewCellProtocol {
    static func size(with input: TestBanner?, constrainedTo parentSize: CGSize?) -> CGSize? {
        CGSize(width: 100, height: 50)
    }
    var configurer: (NibNoIdentifierCell, TestBanner) -> Void { { $0.titleLabel.text = $1.title } }
}

/// The nib's reuse identifier is "custom_view_id".
final class NibOtherIdentifierView: UICollectionReusableView, SSCollectionReusableViewProtocol {
    var title: String?

    static func size(with input: TestHeaderData?, constrainedTo parentSize: CGSize?) -> CGSize? {
        CGSize(width: parentSize?.width ?? 0, height: 30)
    }
    var configurer: (NibOtherIdentifierView, TestHeaderData) -> Void { { $0.title = $1.title } }
}

/// Nibs whose own reuse identifier differs from the class name. UIKit throws
/// an exception on dequeue if such a nib is registered under the class name.
@MainActor
final class NibReuseIdentifierTests: XCTestCase {
    private let modes: [SSCollectionViewPresenter.DataSourceMode] = [.traditional, .diffable]

    private func show(_ cv: UICollectionView, _ mode: SSCollectionViewPresenter.DataSourceMode) {
        if mode == .diffable {
            cv.ss.applySnapshot(animated: false)
        } else {
            cv.reloadData()
        }
        attachToWindow(cv)
        drainMainQueue()
        cv.layoutIfNeeded()
    }

    private func titles<Cell: NibTitleCell>(of type: Cell.Type, in cv: UICollectionView) -> [String] {
        cv.visibleCells.compactMap { ($0 as? Cell)?.titleLabel.text }.sorted()
    }

    func test_cells_with_other_or_no_identifier_in_nib_are_shown() {
        for mode in modes {
            // Given — nibs are in the test bundle, so register them from there
            let cv = makeCollectionView(dataSourceMode: mode)
            cv.registerCell(NibOtherIdentifierCell.self, for: .module)
            cv.registerCell(NibNoIdentifierCell.self, for: .module)
            _ = cv.ss.buildViewModel { builder in
                builder.section {
                    builder.cells(makeSampleBanners(2), cellType: NibOtherIdentifierCell.self)
                    builder.cells(makeSampleBanners(3), cellType: NibNoIdentifierCell.self)
                }
            }

            // When
            show(cv, mode)

            // Then
            XCTAssertEqual(titles(of: NibOtherIdentifierCell.self, in: cv), makeSampleBanners(2).map(\.title), "\(mode)")
            XCTAssertEqual(titles(of: NibNoIdentifierCell.self, in: cv), makeSampleBanners(3).map(\.title), "\(mode)")
        }
    }

    func test_header_and_footer_with_other_identifier_in_nib_are_shown() throws {
        for mode in modes {
            // Given
            let cv = makeCollectionView(dataSourceMode: mode)
            cv.registerHeader(NibOtherIdentifierView.self, bundle: .module)
            cv.registerFooter(NibOtherIdentifierView.self, bundle: .module)
            _ = cv.ss.buildViewModel { builder in
                builder.section {
                    builder.header(TestHeaderData(title: "header"), viewType: NibOtherIdentifierView.self)
                    builder.footer(TestHeaderData(title: "footer"), viewType: NibOtherIdentifierView.self)
                    builder.cells(makeSampleBanners(1), cellType: TestBannerCell.self)
                }
            }

            // When
            show(cv, mode)

            // Then
            for (kind, title) in [(UICollectionView.elementKindSectionHeader, "header"),
                                  (UICollectionView.elementKindSectionFooter, "footer")] {
                let view = cv.supplementaryView(forElementKind: kind, at: IndexPath(item: 0, section: 0))
                XCTAssertEqual((view as? NibOtherIdentifierView)?.title, title, "\(mode)")
            }
        }
    }
}
