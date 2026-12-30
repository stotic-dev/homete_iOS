//
//  IncompleteHouseworkListViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

@MainActor
struct IncompleteHouseworkListViewModelTest {

    private let today = Date.previewDate(year: 2026, month: 1, day: 1)
    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    private let members = CohabitantMemberList(value: [.init(id: "own", userName: "たいち")], ownId: "own")
    private let laundry = HouseworkItem.makeForTest(
        id: "laundry",
        indexedDate: .previewDate(year: 2026, month: 1, day: 1),
        title: "洗濯",
        point: 10
    )
    private let tasks = TaskTracker()

    @Test("家事の「完了にする」を押すと、その家事を完了にするシートを開いた直後の状態で出す")
    func completeTappedPresentsCompletion() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.completeTapped(id: "laundry"))

        // Assert

        let expectedState = HouseworkCompleteViewModel.State(
            allocation: .init(memberIds: ["own"], selectedIds: ["own"], basePoint: 10)
        )
        #expect(viewModel.completion?.item == HouseworkBoardItem(originalItem: laundry, isRegistered: true))
        #expect(viewModel.completion?.state == expectedState)
    }

    @Test("一覧に無いIDでは、シートを出さない")
    func completeTappedIgnoresUnknownItem() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.completeTapped(id: "unknown"))

        // Assert

        #expect(viewModel.completion == nil)
    }

    @Test("メニューで「完了にする」を選ぶと、完了にするシートを出す")
    func menuCompletePresentsCompletion() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.menuActionSelected(.complete, id: "laundry"))

        // Assert

        #expect(viewModel.completion?.item == HouseworkBoardItem(originalItem: laundry, isRegistered: true))
    }

    @Test("メニューで「やらない」を選ぶと、クイックアクションで「やらない」にする")
    func menuRemoveIsForwardedToQuickActions() async {
        // Arrange

        let calls = TestBox<[[HouseworkSkipCommand]]>(value: [])
        let viewModel = makeViewModel(commandClient: .init(skip: { commands, _ in calls.value.append(commands) }))

        // Act

        viewModel.send(.menuActionSelected(.remove, id: "laundry"))
        await tasks.waitUntilIdle()

        // Assert

        #expect(calls.value == [[.init(item: laundry, isRegistered: true)]])
    }

    @Test("メニューには、ありがとう・手伝った人の追加を出さない")
    func menuActions() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        let actual = viewModel.menuActions(for: .init(originalItem: laundry, isRegistered: true))

        // Assert

        #expect(actual == [.complete, .postponeToTomorrow, .remove])
    }

    @Test("完了にする前に下へスワイプすると、シートを閉じ、シートのViewModelも閉じる")
    func dismissClosesCompletion() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.completeTapped(id: "laundry"))
        let completion = viewModel.completion

        // Act

        viewModel.send(.completionDismissed)

        // Assert

        #expect(viewModel.completion == nil)
        #expect(completion?.isClosed == true)
    }

    @Test("シートを閉じた後に完了が失敗したら、家事を未完了に戻し、行のクイックアクションと同じアラートで失敗を出す")
    func completionFailedAfterClose_showsQuickActionError() async {
        // Arrange

        let viewModel = makeViewModel(commandClient: .init(complete: { _, _ in throw DomainError.noNetwork }))
        viewModel.send(.completeTapped(id: "laundry"))
        viewModel.completion?.send(.completeTapped)
        viewModel.completion?.send(.praiseFinished)

        // Act

        await tasks.waitUntilIdle()

        // Assert

        #expect(FailureResult(
            isPresentingCompletion: viewModel.completion != nil,
            incompleteIds: viewModel.summary.incompleteItems.map(\.id),
            quickActions: viewModel.quickActions.state
        ) == .init(isPresentingCompletion: false, incompleteIds: ["laundry"], quickActions: .init(error: .noNetwork)))
    }

    @Test("日付が変わると、その日の家事で一覧を組み立て直す")
    func contextChangedRebuildsSummary() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.contextChanged(.init(
            now: .previewDate(year: 2026, month: 1, day: 2),
            account: account,
            members: members,
            templateContext: .init(metadata: nil, houseworkTemplate: [])
        )))

        // Assert

        // 1月2日の家事は無い
        let expected = TodayHouseworkSummary(
            allItems: [],
            incompleteItems: [],
            progress: 0,
            displayState: .empty,
            displayIncompleteItems: [],
            hasMoreIncomplete: false
        )
        #expect(viewModel.summary == expected)
    }

    // MARK: - Helper

    private func makeViewModel(commandClient: HouseworkCommandClient = .previewValue)
        -> IncompleteHouseworkListViewModel {
        IncompleteHouseworkListViewModel(
            context: .init(
                now: today,
                account: account,
                members: members,
                templateContext: .init(metadata: nil, houseworkTemplate: [])
            ),
            houseworkListStore: HouseworkListStore(
                houseworkCommandClient: commandClient,
                items: [.init(items: [laundry], metaData: .init(indexedDate: .init(value: today)))]
            ),
            calendar: .japanese,
            tasks: tasks
        )
    }

}

private struct FailureResult: Equatable {

    let isPresentingCompletion: Bool
    let incompleteIds: [String]
    let quickActions: HouseworkQuickActionViewModel.State

}
