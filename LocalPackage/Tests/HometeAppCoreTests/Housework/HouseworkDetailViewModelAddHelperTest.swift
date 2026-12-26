//
//  HouseworkDetailViewModelAddHelperTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

/// 家事詳細から開く、手伝った人を足すシート
@MainActor
struct HouseworkDetailViewModelAddHelperTest {

    /// 自分が1人で完了にした家事
    private let completedByOwn = HouseworkItem.makeForTest(
        id: "laundry",
        indexedDate: .previewDate(year: 2026, month: 1, day: 1),
        title: "洗濯",
        point: 10,
        state: .completed,
        executorId: "own"
    )

    @Test("「手伝った人を追加」を押すと、その家事に手伝った人を足すシートを開いた直後の状態で出す")
    func addHelperTappedPresentsAddHelper() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: completedByOwn)

        // Act

        viewModel.send(.actionTapped(.addHelper))

        // Assert

        let expectedItem = HouseworkBoardItem(originalItem: completedByOwn, isRegistered: true)
        let expectedState = HouseworkAddHelperViewModel.State(allocation: .init(
            memberIds: ["own", "partner"],
            selectedIds: ["own"],
            basePoint: 10,
            lockedIds: ["own"]
        ))
        #expect(viewModel.addHelper?.item == expectedItem)
        #expect(viewModel.addHelper?.state == expectedState)
    }

    @Test("下へスワイプすると、手伝った人を足すシートを閉じ、シートのViewModelも閉じる")
    func addHelperDismissedClosesAddHelper() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: completedByOwn)
        viewModel.send(.actionTapped(.addHelper))
        let addHelper = viewModel.addHelper

        // Act

        viewModel.send(.addHelperDismissed)

        // Assert

        #expect(viewModel.addHelper == nil)
        #expect(addHelper?.isClosed == true)
    }

    @Test("保存している途中は、下へスワイプしても閉じない")
    func addHelperDismissedWhileSavingIsIgnored() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: completedByOwn)
        viewModel.send(.actionTapped(.addHelper))
        viewModel.addHelper?.send(.memberToggled(userId: "partner"))
        viewModel.addHelper?.send(.saveTapped)

        // Act

        viewModel.send(.addHelperDismissed)

        // Assert

        let expected = HouseworkAddHelperViewModel.State(
            allocation: .init(
                memberIds: ["own", "partner"],
                selectedIds: ["own", "partner"],
                basePoint: 10,
                lockedIds: ["own"]
            ),
            isSaving: true
        )
        #expect(viewModel.addHelper?.state == expected)
    }

    @Test("手伝った人を保存できたら、手伝った人を足すシートを閉じる")
    func addHelperSavedClosesAddHelper() async {
        // Arrange

        let viewModel = fixture.makeViewModel(item: completedByOwn)
        viewModel.send(.actionTapped(.addHelper))
        viewModel.addHelper?.send(.memberToggled(userId: "partner"))

        // Act

        viewModel.addHelper?.send(.saveTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.addHelper == nil)
    }

    // MARK: - Helper

    private let fixture = HouseworkDetailViewModelFixture()

}
