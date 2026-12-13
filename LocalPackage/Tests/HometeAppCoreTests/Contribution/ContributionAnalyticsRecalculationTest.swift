//
//  ContributionAnalyticsRecalculationTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

/// 貢献度の分析画面で、貢献度が変わった後の集計と期間の切り替えが重なったとき
@MainActor
struct ContributionAnalyticsRecalculationTest {

    private let calendar = Calendar.japanese
    private let now = Date.previewDate(year: 2026, month: 1, day: 15, hour: 12)
    private let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    private var expectation: ContributionAnalyticsExpectation {
        .init(calendar: calendar, members: members)
    }

    /// 1/10に自分が終えた家事
    private let laundry = HouseworkItem.makeForTest(
        id: "laundry",
        indexedDate: .previewDate(year: 2026, month: 1, day: 10),
        point: 30,
        state: .completed,
        executorId: "own"
    )
    /// 追加のフェッチで後から届く、1/12に自分が終えた家事
    private let cleaning = HouseworkItem.makeForTest(
        id: "cleaning",
        indexedDate: .previewDate(year: 2026, month: 1, day: 12),
        point: 10,
        state: .completed,
        executorId: "own"
    )

    @Test("貢献度が変わった後の集計を終える前に、基準日を変えずに種別を変えても、変わった後の貢献度で集計する")
    func periodTypeSelectedDuringRecalculationUsesLatestContribution() async {
        // Arrange

        let store = ContributionStore.makeForTest(
            items: [laundry],
            fetchedRange: Date.previewDate(year: 2026, month: 1, day: 1) ... now,
            calendar: calendar,
            olderItems: [cleaning]
        )
        await store.waitUntilLoaded()
        let tasks = TaskTracker()
        let viewModel = ContributionAnalyticsViewModel(
            context: .init(
                now: now,
                members: members,
                account: .init(id: "own", userName: "たいち", cohabitantId: "cohabitant"),
                isPremium: false,
                isAdsEnabled: true
            ),
            contributionStore: store,
            analyticsClient: .init(),
            calendar: calendar,
            tasks: tasks
        )
        viewModel.send(.contributionChanged)
        await tasks.waitUntilIdle()
        // 貢献度を変える（追加でフェッチした家事が反映される）
        await store.fetchIfNeeded(
            until: .previewDate(year: 2025, month: 12, day: 1),
            cohabitantId: "cohabitant",
            calendar: calendar
        )
        // 変わった後の集計は、終える前に次の操作が来る
        viewModel.send(.contributionChanged)

        // Act

        viewModel.send(.periodTypeSelected(.week))
        await tasks.waitUntilIdle()

        // Assert

        let period = DisplayPointPeriod(type: .week, anchor: now)
        let expected = ContributionAnalyticsViewModel.State(
            selectedPeriod: period,
            analytics: expectation.onJanuary15(
                period,
                achieved: ["own": [
                    .previewDate(year: 2026, month: 1, day: 10): 30,
                    .previewDate(year: 2026, month: 1, day: 12): 10,
                ]]
            )
        )
        #expect(viewModel.state == expected)
    }

}
