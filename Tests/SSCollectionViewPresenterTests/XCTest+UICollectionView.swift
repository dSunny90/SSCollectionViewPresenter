//
//  XCTest+UICollectionView.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2024/06/23.
//

import XCTest

@MainActor
extension XCTest {
    /// Attaches the collection view to a window and forces a full layout pass.
    func attachToWindow(_ cv: UICollectionView) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
        window.addSubview(cv)
        window.makeKeyAndVisible()
        cv.frame = CGRect(x: 0, y: 0, width: 375, height: 667)
        cv.setNeedsLayout()
        cv.layoutIfNeeded()
    }

    /// Waits until every block already queued on the main queue has run.
    ///
    /// The main queue is serial, so once a block enqueued now has run, all
    /// earlier `DispatchQueue.main.async` work has run too. Unlike a fixed
    /// sleep, this does not depend on how busy the main thread is.
    func drainMainQueue(timeout: TimeInterval = 2.0) {
        let drained = XCTestExpectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        _ = XCTWaiter.wait(for: [drained], timeout: timeout)
    }

    /// Returns all cell layout attributes sorted by section then item.
    func sortedCellAttributes(
        _ cv: UICollectionView,
        section: Int? = nil
    ) -> [UICollectionViewLayoutAttributes] {
        let allAttrs = cv.collectionViewLayout.layoutAttributesForElements(
            in: CGRect(x: -5000, y: 0, width: 50000, height: 50000)
        ) ?? []
        let cells = allAttrs
            .filter { $0.representedElementCategory == .cell }
            .sorted {
                if $0.indexPath.section != $1.indexPath.section {
                    return $0.indexPath.section < $1.indexPath.section
                }
                return $0.indexPath.item < $1.indexPath.item
            }
        if let section {
            return cells.filter { $0.indexPath.section == section }
        }
        return cells
    }
}
