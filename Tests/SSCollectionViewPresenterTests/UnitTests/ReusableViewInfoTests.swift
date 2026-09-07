//
//  ReusableViewInfoTests.swift
//  SSCollectionViewPresenter
//
//  Created by SunSoo Jeon on 2024/06/11.
//

import XCTest
@testable import SSCollectionViewPresenter
import UIKit

@MainActor
final class ReusableViewInfoTests: XCTestCase {
    // MARK: - ReusableViewInfo Stores Data

    func test_reusable_view_info_stores_content_data() {
        // Given
        let headerData = TestHeaderData(title: "Test Header")
        let headerInfo = SSCollectionViewModel.ReusableViewInfo(BindingStore<TestHeaderData, TestHeaderView>(state: headerData))

        // Then
        XCTAssertTrue(headerInfo.binderType == TestHeaderView.self)
    }

    func test_reusable_view_info_view_size() {
        // Given
        let headerData = TestHeaderData(title: "Test Header")
        let headerInfo = SSCollectionViewModel.ReusableViewInfo(BindingStore<TestHeaderData, TestHeaderView>(state: headerData))

        // When
        let size = headerInfo.size(constrainedTo: CGSize(width: 375, height: 667))

        // Then
        XCTAssertEqual(size, CGSize(width: 375, height: 50))
    }

    func test_reusable_view_info_apply_binds_header_data() {
        // Given
        let headerData = TestHeaderData(title: "TestHeader")
        let info = SSCollectionViewModel.ReusableViewInfo(BindingStore<TestHeaderData, TestHeaderView>(state: headerData))
        let view = TestHeaderView()

        // When
        info.apply(to: view)

        // Then
        XCTAssertEqual(view.titleLabel.text, "TestHeader")
    }

    func test_reusable_view_info_will_display_calls_view_method() {
        // Given
        let headerData = TestHeaderData(title: "Hello, World!")
        let info = SSCollectionViewModel.ReusableViewInfo(BindingStore<TestHeaderData, TestHeaderView>(state: headerData))
        let view = TestHeaderView()

        // When
        info.willDisplay(to: view)

        // Then
        XCTAssertTrue(view.willDisplayCalled)
    }

    func test_reusable_view_info_did_end_displaying_calls_view_method() {
        // Given
        let headerData = TestHeaderData(title: "Hello, SSCollectionViewPresenter!")
        let info = SSCollectionViewModel.ReusableViewInfo(BindingStore<TestHeaderData, TestHeaderView>(state: headerData))
        let view = TestHeaderView()

        // When
        info.didEndDisplaying(to: view)

        // Then
        XCTAssertTrue(view.didEndDisplayingCalled)
    }

    // MARK: - Action Closure

    func test_reusable_view_info_action_closure_initially_nil() {
        // Given
        let headerData = TestHeaderData(title: "Test Header")
        let info = SSCollectionViewModel.ReusableViewInfo(BindingStore<TestHeaderData, TestHeaderView>(state: headerData))

        // Then
        XCTAssertNil(info.actionClosure)
    }
}
