//
//  HouseworkDetailViewModelRequestTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

/// 家事詳細から家事をお願いする・取り下げる（ADR-0087）
@MainActor
struct HouseworkDetailViewModelRequestTest {

    private let incomplete = HouseworkItem.makeForTest(
        id: "laundry",
        indexedDate: .previewDate(year: 2026, month: 1, day: 1),
        title: "洗濯",
        state: .incomplete
    )
    /// 自分がパートナーにお願いした家事
    private let requested = HouseworkItem.makeForTest(
        id: "laundry",
        indexedDate: .previewDate(year: 2026, month: 1, day: 1),
        title: "洗濯",
        state: .incomplete,
        request: .init(
            requesteeId: "partner",
            requesterId: "own",
            requestedAt: .previewDate(year: 2026, month: 1, day: 1)
        )
    )

    @Test("お願いしていない未完了の家事では、お願いするを出す")
    func actionsForIncomplete() {
        // Act

        let viewModel = fixture.makeViewModel(item: incomplete)

        // Assert

        #expect(viewModel.actions == [.complete, .request, .postpone, .remove])
    }

    @Test("2人暮らしでパートナーにお願い中の家事では、ほかにお願いできる人がいないので取り下げるだけを出す")
    func actionsForRequestedWithoutOtherCandidate() {
        // Act

        let viewModel = fixture.makeViewModel(item: requested)

        // Assert

        #expect(viewModel.actions == [.complete, .withdrawRequest, .postpone, .remove])
    }

    @Test("「お願いする…」を押すと、その家事をお願いするシートを、選べる1人を選んだ状態で出す")
    func requestTappedPresentsRequest() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: incomplete)

        // Act

        viewModel.send(.actionTapped(.request))

        // Assert

        let expectedItems = [HouseworkBoardItem(originalItem: incomplete, isRegistered: true)]
        #expect(viewModel.request?.items == expectedItems)
        #expect(viewModel.request?.state == .init(selectedMemberId: "partner"))
    }

    @Test("下へスワイプすると、お願いするシートを閉じ、シートのViewModelも閉じる")
    func requestDismissedClosesRequest() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: incomplete)
        viewModel.send(.actionTapped(.request))
        let request = viewModel.request

        // Act

        viewModel.send(.requestDismissed)

        // Assert

        #expect(viewModel.request == nil)
        #expect(request?.isClosed == true)
    }

    @Test("お願いしている途中は、下へスワイプしても閉じない")
    func requestDismissedWhileSavingIsIgnored() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: incomplete)
        viewModel.send(.actionTapped(.request))
        viewModel.request?.send(.requestTapped)

        // Act

        viewModel.send(.requestDismissed)

        // Assert

        #expect(viewModel.request?.state == .init(selectedMemberId: "partner", isSaving: true))
    }

    @Test("お願いできたら、お願いするシートを閉じる")
    func requestedClosesRequest() async {
        // Arrange

        let viewModel = fixture.makeViewModel(item: incomplete)
        viewModel.send(.actionTapped(.request))

        // Act

        viewModel.request?.send(.requestTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.request == nil)
    }

    @Test("「お願いを取り下げる」を押すと、その家事のお願いを取り下げ、詳細は開いたままにする")
    func withdrawRequestTapped() async {
        // Arrange

        let withdrawn = TestBox<[[String]]>(value: [])
        var outcomes: [HouseworkDetailViewModel.Outcome] = []
        let viewModel = fixture.makeViewModel(
            item: requested,
            storedItems: [requested],
            commandClient: .init(withdrawRequest: { houseworkIds, _ in withdrawn.value.append(houseworkIds) }),
            onFinish: { outcomes.append($0) }
        )

        // Act

        viewModel.send(.actionTapped(.withdrawRequest))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(withdrawn.value == [["laundry"]])
        #expect(outcomes == [])
    }

    @Test("取り下げに失敗したら、エラーを出す")
    func withdrawRequestFailed() async {
        // Arrange

        let viewModel = fixture.makeViewModel(
            item: requested,
            storedItems: [requested],
            commandClient: .init(withdrawRequest: { _, _ in throw DomainError.noNetwork })
        )

        // Act

        viewModel.send(.actionTapped(.withdrawRequest))
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkDetailViewModel.State(
            item: .init(originalItem: requested, isRegistered: true),
            error: .noNetwork
        )
        #expect(viewModel.state == expected)
    }

    // MARK: - Helper

    private let fixture = HouseworkDetailViewModelFixture()

}
