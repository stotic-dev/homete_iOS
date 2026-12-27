//
//  HouseworkDetailViewModelThanksTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

/// 家事詳細から開く、ありがとうを伝えるシート
@MainActor
struct HouseworkDetailViewModelThanksTest {

    /// 同居人が完了にした家事
    private let completedByPartner = HouseworkItem.makeForTest(
        id: "laundry",
        indexedDate: .previewDate(year: 2026, month: 1, day: 1),
        title: "洗濯",
        point: 10,
        state: .completed,
        executorId: "partner"
    )

    @Test("「ありがとうを伝える」を押すと、その家事にありがとうを伝えるシートを開いた直後の状態で出す")
    func sendThanksTappedPresentsThanks() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: completedByPartner)

        // Act

        viewModel.send(.actionTapped(.sendThanks))

        // Assert

        let expected = ThanksResult(
            state: .init(item: boardItem),
            thanks: .init(item: boardItem, state: .init(draft: .init(sentThanks: nil)))
        )
        #expect(ThanksResult(viewModel) == expected)
    }

    @Test("下へスワイプすると、ありがとうを伝えるシートを閉じ、シートのViewModelも閉じる")
    func thanksDismissedClosesThanks() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: completedByPartner)
        viewModel.send(.actionTapped(.sendThanks))
        let thanks = viewModel.thanks

        // Act

        viewModel.send(.thanksDismissed)

        // Assert

        let expected = ThanksResult(state: .init(item: boardItem), thanks: nil, isReleasedSheetClosed: true)
        #expect(ThanksResult(viewModel, released: thanks) == expected)
    }

    @Test("送っている途中は、下へスワイプしても閉じない")
    func thanksDismissedWhileSendingIsIgnored() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: completedByPartner)
        viewModel.send(.actionTapped(.sendThanks))
        viewModel.thanks?.send(.messageChanged("ありがとう"))
        viewModel.thanks?.send(.sendTapped)

        // Act

        viewModel.send(.thanksDismissed)

        // Assert

        let expected = ThanksResult(
            state: .init(item: boardItem),
            thanks: .init(
                item: boardItem,
                state: .init(draft: .init(message: "ありがとう", sentThanks: nil), isSending: true)
            )
        )
        #expect(ThanksResult(viewModel) == expected)
    }

    @Test("シートで初めてありがとうを伝えると、シートを手放し、閉じきるのを待って演出を出す")
    func thanksSentFirst() async {
        // Arrange

        let viewModel = fixture.makeViewModel(item: completedByPartner)
        viewModel.send(.actionTapped(.sendThanks))
        let thanks = viewModel.thanks
        thanks?.send(.messageChanged("ありがとう"))

        // Act

        thanks?.send(.sendTapped)
        await fixture.tasks.waitUntilIdle()
        await waitUntilThanksShown(in: viewModel)

        // Assert

        let expected = ThanksResult(
            state: .init(item: thankedBoardItem, hasPendingThanksFeedback: true),
            thanks: nil,
            isReleasedSheetClosed: true
        )
        #expect(ThanksResult(viewModel, released: thanks) == expected)
    }

    @Test("シートが閉じきると、待っていた演出を出す")
    func thanksDisappearedShowsFeedback() async {
        // Arrange

        let viewModel = fixture.makeViewModel(item: completedByPartner)
        viewModel.send(.actionTapped(.sendThanks))
        viewModel.thanks?.send(.messageChanged("ありがとう"))
        viewModel.thanks?.send(.sendTapped)
        await fixture.tasks.waitUntilIdle()
        await waitUntilThanksShown(in: viewModel)

        // Act

        viewModel.send(.thanksDisappeared)

        // Assert

        let expected = ThanksResult(state: .init(item: thankedBoardItem, thanksFeedbackCount: 1), thanks: nil)
        #expect(ThanksResult(viewModel) == expected)
    }

    @Test("ありがとうを伝えずに閉じきっても、演出を出さない")
    func thanksDisappearedWithoutSendingShowsNoFeedback() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: completedByPartner)
        viewModel.send(.actionTapped(.sendThanks))
        viewModel.send(.thanksDismissed)

        // Act

        viewModel.send(.thanksDisappeared)

        // Assert

        #expect(ThanksResult(viewModel) == ThanksResult(state: .init(item: boardItem), thanks: nil))
    }

    // MARK: - Helper

    private let fixture = HouseworkDetailViewModelFixture()
    private var boardItem: HouseworkBoardItem {
        .init(originalItem: completedByPartner, isRegistered: true)
    }

    /// ありがとうを伝えた後に出す家事。応答を待たずに、伝えたありがとうを載せて出す
    private var thankedBoardItem: HouseworkBoardItem {
        .init(
            originalItem: .makeForTest(
                id: "laundry",
                indexedDate: .previewDate(year: 2026, month: 1, day: 1),
                title: "洗濯",
                point: 10,
                state: .completed,
                executorId: "partner",
                thanks: ["own": .init(comment: "ありがとう", sentAt: fixture.today)]
            ),
            isRegistered: true
        )
    }

    /// 家事の一覧に楽観的に出したありがとうを、詳細が取り込むまで待つ
    ///
    /// 詳細は一覧の変化を見て、次の順番で取り込むので、`TaskTracker`を待つだけでは取り込み終えていないことがある
    private func waitUntilThanksShown(in viewModel: HouseworkDetailViewModel) async {
        while viewModel.state.item.originalItem.thanks.isEmpty {
            await Task.yield()
        }
    }

}

/// 家事詳細の状態と、その上に出しているありがとうを伝えるシートの中身
private struct ThanksResult: Equatable {

    struct Sheet: Equatable {

        let item: HouseworkBoardItem
        let state: HouseworkThanksViewModel.State

    }

    let state: HouseworkDetailViewModel.State
    let thanks: Sheet?
    /// 手放したシートのViewModelが閉じたか。手放したシートを見ないときは`nil`
    let isReleasedSheetClosed: Bool?

    init(state: HouseworkDetailViewModel.State, thanks: Sheet?, isReleasedSheetClosed: Bool? = nil) {
        self.state = state
        self.thanks = thanks
        self.isReleasedSheetClosed = isReleasedSheetClosed
    }

    @MainActor
    init(_ viewModel: HouseworkDetailViewModel, released: HouseworkThanksViewModel? = nil) {
        self.init(
            state: viewModel.state,
            thanks: viewModel.thanks.map { Sheet(item: $0.item, state: $0.state) },
            isReleasedSheetClosed: released?.isClosed
        )
    }

}
