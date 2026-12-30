//
//  DashboardViewModelQuickActionTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

/// ダッシュボードの今日の家事・やり残している家事の行のクイックアクション
@MainActor
struct DashboardViewModelQuickActionTest {

    private let today = Date.previewDate(year: 2026, month: 1, day: 1)
    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    private let members = CohabitantMemberList(value: [.init(id: "own", userName: "たいち")], ownId: "own")
    private let noTemplate = HouseworkTemplateContext(metadata: nil, houseworkTemplate: [])
    private let tasks = TaskTracker()
    /// 今日の未完了の家事
    private let laundry = HouseworkItem.makeForTest(
        id: "laundry",
        indexedDate: .previewDate(year: 2026, month: 1, day: 1),
        title: "洗濯",
        point: 10
    )
    /// 昨日のやり残しの家事
    private let trash = HouseworkItem.makeForTest(
        id: "trash",
        indexedDate: .previewDate(year: 2025, month: 12, day: 31),
        title: "ゴミ出し",
        point: 5
    )

    @Test("今日の家事の行のメニューで「完了にする」を選ぶと、今日の家事が完了にするシートを出す")
    func menuCompleteOnTodayPresentsTodayCompletion() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.menuActionSelected(.complete, itemId: "laundry"))

        // Assert

        let expected = DashboardSheets(
            today: .init(
                item: .init(originalItem: laundry, isRegistered: true),
                state: .init(allocation: .init(memberIds: ["own"], selectedIds: ["own"], basePoint: 10))
            ),
            past: nil,
            quickActions: .init()
        )
        #expect(DashboardSheets(viewModel) == expected)
    }

    @Test(
        "今日の家事・やり残している家事の完了にするシートを閉じた後に完了が失敗したら、行のクイックアクションのアラートで出す",
        arguments: ["laundry", "trash"]
    )
    func completionFailedAfterClose_showsQuickActionError(itemId: String) async {
        // Arrange

        let viewModel = makeViewModel(commandClient: .init(complete: { _, _ in throw DomainError.noNetwork }))
        viewModel.send(.menuActionSelected(.complete, itemId: itemId))
        let completion = viewModel.today.completion ?? viewModel.pastIncomplete.completion
        completion?.send(.completeTapped)
        completion?.send(.praiseFinished)

        // Act

        await tasks.waitUntilIdle()

        // Assert

        #expect(DashboardSheets(viewModel) == .init(today: nil, past: nil, quickActions: .init(error: .noNetwork)))
    }

    @Test("やり残している家事の行のメニューで「完了にする」を選ぶと、やり残している家事が完了にするシートを出す")
    func menuCompleteOnPastPresentsPastCompletion() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.menuActionSelected(.complete, itemId: "trash"))

        // Assert

        let expected = DashboardSheets(
            today: nil,
            past: .init(
                item: .init(originalItem: trash, isRegistered: true),
                state: .init(allocation: .init(memberIds: ["own"], selectedIds: ["own"], basePoint: 5))
            ),
            quickActions: .init()
        )
        #expect(DashboardSheets(viewModel) == expected)
    }

    @Test("やり残している家事の行のメニューで「やらない」を選ぶと、クイックアクションで「やらない」にする")
    func menuRemoveOnPastIsForwardedToQuickActions() async {
        // Arrange

        let calls = TestBox<[[HouseworkSkipCommand]]>(value: [])
        let viewModel = makeViewModel(commandClient: .init(skip: { commands, _ in calls.value.append(commands) }))

        // Act

        viewModel.send(.menuActionSelected(.remove, itemId: "trash"))
        await tasks.waitUntilIdle()

        // Assert

        #expect(calls.value == [[.init(item: trash, isRegistered: true)]])
    }

    @Test("画面の外から決まる値が変わると、行のクイックアクションにも日付・アカウント・テンプレートを渡す")
    func contextChangedForwardsToQuickActions() {
        // Arrange

        let viewModel = makeViewModel()
        let tomorrow = Date.previewDate(year: 2026, month: 1, day: 2)
        let context = DashboardViewModel.Context(
            now: tomorrow,
            template: nil,
            hasTemplate: false,
            members: members,
            account: account,
            isPremium: false,
            isAdsEnabled: true,
            templateContext: noTemplate
        )

        // Act

        viewModel.send(.contextChanged(context))

        // Assert

        #expect(viewModel.quickActions.context == .init(account: account, now: tomorrow, templateContext: noTemplate))
    }

}

private extension DashboardViewModelQuickActionTest {

    func makeViewModel(commandClient: HouseworkCommandClient = .previewValue) -> DashboardViewModel {
        DashboardViewModel(
            context: .init(
                now: today,
                template: nil,
                hasTemplate: false,
                members: members,
                account: account,
                isPremium: false,
                isAdsEnabled: true,
                templateContext: noTemplate
            ),
            houseworkListStore: HouseworkListStore(
                houseworkCommandClient: commandClient,
                items: [
                    .init(items: [laundry], metaData: .init(indexedDate: laundry.indexedDate)),
                    .init(items: [trash], metaData: .init(indexedDate: trash.indexedDate)),
                ]
            ),
            contributionStore: .makeForTest(items: [], fetchedRange: today ... today, calendar: .japanese),
            cohabitantStore: CohabitantStore(),
            encouragementCommentStore: .init(comment: nil),
            encouragementDisplayRecordClient: .previewValue,
            analyticsClient: .init(),
            intentDonationClient: .init(),
            calendar: .japanese,
            tasks: tasks,
            resubscribe: { _ in }
        )
    }

}

/// ダッシュボードの上に出しているもの。今日の家事・やり残している家事の完了にするシートと、行のクイックアクションの確認・エラー
private struct DashboardSheets: Equatable {

    struct Completion: Equatable {

        let item: HouseworkBoardItem
        let state: HouseworkCompleteViewModel.State

    }

    let today: Completion?
    let past: Completion?
    let quickActions: HouseworkQuickActionViewModel.State

    init(today: Completion?, past: Completion?, quickActions: HouseworkQuickActionViewModel.State) {
        self.today = today
        self.past = past
        self.quickActions = quickActions
    }

    @MainActor
    init(_ viewModel: DashboardViewModel) {
        self.init(
            today: viewModel.today.completion.map { Completion(item: $0.item, state: $0.state) },
            past: viewModel.pastIncomplete.completion.map { Completion(item: $0.item, state: $0.state) },
            quickActions: viewModel.quickActions.state
        )
    }

}
