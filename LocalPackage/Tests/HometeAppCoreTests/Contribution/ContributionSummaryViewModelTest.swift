//
//  ContributionSummaryViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct ContributionSummaryViewModelTest {

    private let calendar = Calendar.japanese
    private let now = Date.previewDate(year: 2026, month: 1, day: 15, hour: 12)
    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    private let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    private let items: [HouseworkItem] = [
        // 今月に自分が終えた家事
        .makeForTest(
            id: "january",
            indexedDate: .previewDate(year: 2026, month: 1, day: 10),
            point: 30,
            state: .completed,
            executorId: "own"
        ),
        // 先月にパートナーが終えた家事。今月の集計には入らない
        .makeForTest(
            id: "december",
            indexedDate: .previewDate(year: 2025, month: 12, day: 20),
            point: 20,
            state: .completed,
            executorId: "partner"
        ),
    ]

    @Test("貢献度が変わったと伝えると、今月の分をメンバーごとに集計する")
    func contributionChangedCalculatesSummary() async {
        // Arrange

        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: makeStore(items: items), tasks: tasks)

        // Act

        viewModel.send(.contributionChanged)
        await tasks.waitUntilIdle()

        // Assert

        let expected = ContributionSummaryViewModel.State(summary: .init(items: [
            .init(userId: "own", userName: "たいち", isMe: true, monthlyPoint: .init(value: 30), achievedCount: 1),
            .init(userId: "partner", userName: "はなこ", isMe: false, monthlyPoint: .init(value: 0), achievedCount: 0),
        ]))
        #expect(viewModel.state == expected)
    }

    @Test("メンバーが変わったと伝えると、新しいメンバーで集計し直す")
    func contextChangedRecalculatesWithNewMembers() async {
        // Arrange

        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: makeStore(items: items), tasks: tasks)
        viewModel.send(.contributionChanged)
        await tasks.waitUntilIdle()
        let onlyOwn = CohabitantMemberList(value: [.init(id: "own", userName: "たいち")], ownId: "own")

        // Act

        viewModel.send(.contextChanged(makeContext(members: onlyOwn)))
        await tasks.waitUntilIdle()

        // Assert

        let expected = ContributionSummaryViewModel.State(summary: .init(items: [
            .init(userId: "own", userName: "たいち", isMe: true, monthlyPoint: .init(value: 30), achievedCount: 1),
        ]))
        #expect(viewModel.state == expected)
    }

    @Test("集計を終える前にメンバーが変わっても、変わった後のメンバーの集計を出す")
    func contextChangedDuringCalculationShowsLatestMembers() async {
        // Arrange

        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: makeStore(items: items), tasks: tasks)
        let onlyOwn = CohabitantMemberList(value: [.init(id: "own", userName: "たいち")], ownId: "own")
        viewModel.send(.contributionChanged)

        // Act

        viewModel.send(.contextChanged(makeContext(members: onlyOwn)))
        await tasks.waitUntilIdle()

        // Assert

        let expected = ContributionSummaryViewModel.State(summary: .init(items: [
            .init(userId: "own", userName: "たいち", isMe: true, monthlyPoint: .init(value: 30), achievedCount: 1),
        ]))
        #expect(viewModel.state == expected)
    }

    @Test("「もっと詳しく見る」を押すと、ドネーションして分析画面を出し、出した時点の貢献度で集計を始める")
    func analyticsTappedPresentsAnalytics() async {
        // Arrange

        let donationCount = TestBox(value: 0)
        let tasks = TaskTracker()
        let store = makeStore(items: items)
        await store.waitUntilLoaded()
        let viewModel = makeViewModel(
            store: store,
            intentDonationClient: .init(donateContributionSummary: { donationCount.value += 1 }),
            tasks: tasks
        )

        // Act

        viewModel.send(.analyticsTapped)
        await tasks.waitUntilIdle()

        // Assert

        let period = DisplayPointPeriod(type: .month, anchor: now)
        let expectedAnalytics = await ContributionAnalytics.make(
            contribution: store.contiribution,
            members: members,
            displayPeriod: period,
            calendar: calendar
        )
        #expect(viewModel.analytics?.context == makeContext())
        #expect(viewModel.analytics?.state == .init(selectedPeriod: period, analytics: expectedAnalytics))
        #expect(donationCount.value == 1)
    }

    @Test("App Intentから頼まれて分析画面を出すときは、ドネーションしない")
    func analyticsRequestedByRouteDoesNotDonate() {
        // Arrange

        let donationCount = TestBox(value: 0)
        let viewModel = makeViewModel(
            store: makeStore(items: items),
            intentDonationClient: .init(donateContributionSummary: { donationCount.value += 1 })
        )

        // Act

        viewModel.send(.analyticsRequestedByRoute)

        // Assert

        #expect(viewModel.analytics != nil)
        #expect(donationCount.value == 0)
    }

    @Test("分析画面を出している間に「もっと詳しく見る」が届いても、出し直さない")
    func analyticsTappedIsIgnoredWhilePresenting() {
        // Arrange

        let donationCount = TestBox(value: 0)
        let viewModel = makeViewModel(
            store: makeStore(items: items),
            intentDonationClient: .init(donateContributionSummary: { donationCount.value += 1 })
        )
        viewModel.send(.analyticsTapped)
        let presented = viewModel.analytics

        // Act

        viewModel.send(.analyticsTapped)

        // Assert

        #expect(viewModel.analytics === presented)
        #expect(donationCount.value == 1)
    }

    @Test("出している分析画面にも、変わった外の値を伝える")
    func contextChangedIsForwardedToAnalytics() {
        // Arrange

        let viewModel = makeViewModel(store: makeStore(items: items))
        viewModel.send(.analyticsTapped)

        // Act

        viewModel.send(.contextChanged(makeContext(isPremium: true)))

        // Assert

        #expect(viewModel.analytics?.context == makeContext(isPremium: true))
    }

    @Test("分析画面から戻ると、分析画面のViewModelを閉じて手放す")
    func analyticsDismissedClosesAnalytics() {
        // Arrange

        let viewModel = makeViewModel(store: makeStore(items: items))
        viewModel.send(.analyticsTapped)
        let presented = viewModel.analytics

        // Act

        viewModel.send(.analyticsDismissed)

        // Assert

        #expect(viewModel.analytics == nil)
        #expect(presented?.isClosed == true)
    }

}

private extension ContributionSummaryViewModelTest {

    func makeContext(
        members: CohabitantMemberList? = nil,
        isPremium: Bool = false
    ) -> ContributionSummaryViewModel.Context {
        .init(now: now, members: members ?? self.members, account: account, isPremium: isPremium, isAdsEnabled: true)
    }

    func makeViewModel(
        store: ContributionStore,
        intentDonationClient: IntentDonationClient = .init(),
        tasks: TaskTracker = TaskTracker()
    ) -> ContributionSummaryViewModel {
        ContributionSummaryViewModel(
            context: makeContext(),
            contributionStore: store,
            analyticsClient: .init(),
            intentDonationClient: intentDonationClient,
            calendar: calendar,
            tasks: tasks
        )
    }

    /// 1/1〜今日を取得済みにし、`items`を購読で流す`ContributionStore`を作る
    func makeStore(items: [HouseworkItem]) -> ContributionStore {
        .makeForTest(
            items: items,
            fetchedRange: Date.previewDate(year: 2025, month: 12, day: 1) ... now,
            calendar: calendar
        )
    }

}
