//
//  HouseworkBoardViewModelRequestTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

@MainActor
struct HouseworkBoardViewModelRequestTest {

    /// お願いの関数に渡したもの
    struct RequestCall: Equatable {

        let commands: [HouseworkRequestCommand]
        let requesteeId: String

    }

    private let fixture = HouseworkBoardViewModelFixture()
    private let calls = TestBox<[RequestCall]>(value: [])

    private func makeViewModel() -> HouseworkBoardViewModel {
        let calls = calls
        return fixture.makeViewModel(commandClient: .init(request: { commands, requesteeId, _ in
            calls.value.append(.init(commands: commands, requesteeId: requesteeId))
        }))
    }

    @Test("未完了の家事の行のメニューで、完了にするの次にお願いするを出す")
    func menuActions_incompleteItem_includesRequest() {
        // Arrange

        let viewModel = makeViewModel()
        let item = HouseworkBoardItem(originalItem: fixture.laundry, isRegistered: true)

        // Act

        let actual = viewModel.menuActions(for: item)

        // Assert

        #expect(actual == [.complete, .request, .postponeToTomorrow, .remove])
    }

    @Test("未完了の家事を選んでいると、一括操作にお願いするを出す")
    func selection_incompleteItems_includesRequest() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.selectingChanged(true))
        viewModel.send(.selectionChanged(["laundry"]))

        // Act

        let actual = viewModel.selection.availableActions

        // Assert

        #expect(actual == [.complete, .request, .remove])
    }

    @Test("行のメニューでお願いするを選ぶと、その家事をお願いする人を選ぶシートを出す")
    func menuRequest_presentsRequestSheet() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.menuActionSelected(.request, id: "laundry"))

        // Assert

        let expected = [HouseworkBoardItem(originalItem: fixture.laundry, isRegistered: true)]
        #expect(viewModel.request?.items == expected)
    }

    @Test("まとめてお願いすると、お願いし終えたら選択モードを抜け、シートを閉じる")
    func bulkRequest_requested_exitsSelecting() async {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.selectingChanged(true))
        viewModel.send(.selectionChanged(["laundry"]))

        // Act

        viewModel.send(.bulkActionTapped(.request))
        viewModel.request?.send(.requestTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expected = [RequestCall(
            commands: [.init(item: fixture.laundry, isRegistered: true)],
            requesteeId: "partner"
        )]
        #expect(calls.value == expected)
        #expect(viewModel.request == nil)
        #expect(viewModel.state == .init(dateList: fixture.dateList()))
    }

    @Test("まとめてお願いするシートを、お願いせずに閉じると、選んでいた家事を残す")
    func bulkRequest_cancelled_keepsSelection() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.selectingChanged(true))
        viewModel.send(.selectionChanged(["laundry"]))
        viewModel.send(.bulkActionTapped(.request))

        // Act

        viewModel.request?.send(.closeTapped)

        // Assert

        #expect(viewModel.request == nil)
        #expect(viewModel.state == .init(dateList: fixture.dateList(), isSelecting: true, selectedIds: ["laundry"]))
    }

    @Test("お願いする人を選ぶシートを下へスワイプすると、シートを閉じる")
    func requestDismissed_closesSheet() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.menuActionSelected(.request, id: "laundry"))

        // Act

        viewModel.send(.requestDismissed)

        // Assert

        #expect(viewModel.request == nil)
    }

}
