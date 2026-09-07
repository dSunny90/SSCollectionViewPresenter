//
//  ViewModelCollectionTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2024/06/11.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

@MainActor
final class ViewModelCollectionTests: XCTestCase {
    // MARK: - Subscript

    func test_view_model_subscript_access() {
        // Given
        let sections = [
            SSCollectionViewModel.SectionInfo(items: makeCellInfos(from: makeSampleBanners(3)), identifier: "first"),
            SSCollectionViewModel.SectionInfo(items: makeCellInfos(from: makeSampleBanners(5)), identifier: "second")
        ]
        var vm = SSCollectionViewModel(sections: sections)

        // Then
        XCTAssertEqual(vm[0].identifier, "first")
        XCTAssertEqual(vm[1].identifier, "second")
        XCTAssertEqual(vm[0].count, 3)
        XCTAssertEqual(vm[1].count, 5)

        // When — subscript setter writes through to the backing sections
        vm[1] = SSCollectionViewModel.SectionInfo(items: makeCellInfos(from: makeSampleBanners(2)), identifier: "replaced")

        // Then
        XCTAssertEqual(vm.sections[1].identifier, "replaced")
        XCTAssertEqual(vm.sections[1].count, 2)
        XCTAssertEqual(vm.sections[0].identifier, "first")
    }

    // MARK: - Safe Subscript

    func test_safe_subscript_returns_nil_for_out_of_bounds() {
        // Given
        let array = [11, 30, 90]

        // Then
        XCTAssertEqual(array[safe: 0], 11)
        XCTAssertEqual(array[safe: 2], 90)
        XCTAssertNil(array[safe: 3])
        XCTAssertNil(array[safe: -1])
    }

    func test_safe_subscript_on_empty_collection() {
        // Given
        let empty: [Int] = []

        // Then
        XCTAssertNil(empty[safe: 0])
    }
}
