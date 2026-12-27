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

        #expect(viewModel.thanks?.item == .init(originalItem: completedByPartner, isRegistered: true))
        #expect(viewModel.thanks?.state == .init(draft: .init(sentThanks: nil)))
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

        #expect(viewModel.thanks == nil)
        #expect(thanks?.isClosed == true)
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

        #expect(viewModel.thanks?.state == .init(draft: .init(message: "ありがとう", sentThanks: nil), isSending: true))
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

        // Assert

        let expected = HouseworkDetailViewModel.State(
            item: .init(originalItem: completedByPartner, isRegistered: true),
            hasPendingThanksFeedback: true
        )
        #expect(viewModel.thanks == nil)
        #expect(thanks?.isClosed == true)
        #expect(viewModel.state == expected)
    }

    @Test("シートが閉じきると、待っていた演出を出す")
    func thanksDisappearedShowsFeedback() async {
        // Arrange

        let viewModel = fixture.makeViewModel(item: completedByPartner)
        viewModel.send(.actionTapped(.sendThanks))
        viewModel.thanks?.send(.messageChanged("ありがとう"))
        viewModel.thanks?.send(.sendTapped)
        await fixture.tasks.waitUntilIdle()

        // Act

        viewModel.send(.thanksDisappeared)

        // Assert

        let expected = HouseworkDetailViewModel.State(
            item: .init(originalItem: completedByPartner, isRegistered: true),
            thanksFeedbackCount: 1
        )
        #expect(viewModel.state == expected)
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

        #expect(viewModel.state == .init(item: .init(originalItem: completedByPartner, isRegistered: true)))
    }

    // MARK: - Helper

    private let fixture = HouseworkDetailViewModelFixture()

}
