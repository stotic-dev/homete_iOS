//
//  ContributionLatestAchievedButtonTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

/// 貢献度の分析画面の「直近のデータがある期間を表示」を出すか
@MainActor
struct ContributionLatestAchievedButtonTest {

    private let calendar = Calendar.japanese
    private let now = Date.previewDate(year: 2026, month: 1, day: 15, hour: 12)
    /// 今月（1/10）に自分が終えた家事
    private let januaryItem = HouseworkItem.makeForTest(
        id: "january",
        indexedDate: .previewDate(year: 2026, month: 1, day: 10),
        point: 30,
        state: .completed,
        executorId: "own"
    )

    @Test("集計を終える前は、「直近のデータがある期間を表示」を出さない")
    func hidesLatestAchievedPeriodButtonBeforeCalculation() async {
        // Arrange

        let store = await makeLoadedStore(items: [januaryItem])

        // Act

        let viewModel = makeViewModel(store: store)

        // Assert

        #expect(!viewModel.showsLatestAchievedPeriodButton)
    }

    @Test("集計を終えて期間中に記録があれば、「直近のデータがある期間を表示」を出さない")
    func hidesLatestAchievedPeriodButtonWithRecords() async {
        // Arrange

        let store = await makeLoadedStore(items: [januaryItem])
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, tasks: tasks)

        // Act

        viewModel.send(.contributionChanged)
        await tasks.waitUntilIdle()

        // Assert

        #expect(!viewModel.showsLatestAchievedPeriodButton)
    }

    @Test("集計を終えて期間中に記録が無ければ、「直近のデータがある期間を表示」を出す")
    func showsLatestAchievedPeriodButtonWithoutRecords() async {
        // Arrange

        let store = await makeLoadedStore(items: [januaryItem])
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, tasks: tasks)
        viewModel.send(.contributionChanged)
        await tasks.waitUntilIdle()

        // Act

        // 記録の無い前の月へ戻る
        viewModel.send(.previousPeriodTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.showsLatestAchievedPeriodButton)
    }

}

private extension ContributionLatestAchievedButtonTest {

    func makeViewModel(store: ContributionStore, tasks: TaskTracker = TaskTracker()) -> ContributionAnalyticsViewModel {
        ContributionAnalyticsViewModel(
            context: .init(
                now: now,
                members: .init(value: [.init(id: "own", userName: "たいち")], ownId: "own"),
                account: .init(id: "own", userName: "たいち", cohabitantId: "cohabitant"),
                isPremium: false,
                isAdsEnabled: true
            ),
            contributionStore: store,
            analyticsClient: .init(),
            calendar: calendar,
            tasks: tasks
        )
    }

    /// 1/1〜今日を取得済みにし、`items`を反映した`ContributionStore`を作る
    func makeLoadedStore(items: [HouseworkItem]) async -> ContributionStore {
        let store = ContributionStore.makeForTest(
            items: items,
            fetchedRange: Date.previewDate(year: 2026, month: 1, day: 1) ... now,
            calendar: calendar
        )
        await store.waitUntilLoaded()
        return store
    }

}
