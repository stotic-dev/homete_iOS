//
//  ContributionAnalyticsViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct ContributionAnalyticsViewModelTest {

    private let calendar = Calendar.japanese
    private let now = Date.previewDate(year: 2026, month: 1, day: 15, hour: 12)
    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    private let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    /// 今月（1/10）に自分が終えた家事
    private let januaryItem = HouseworkItem.makeForTest(
        id: "january",
        indexedDate: .previewDate(year: 2026, month: 1, day: 10),
        point: 30,
        state: .completed,
        executorId: "own"
    )

    @Test("最初は、現在日時を基準日にした直近1ヶ月を表示し、集計はまだ無い")
    func initialState() async {
        // Arrange

        let store = await makeLoadedStore(items: [januaryItem])

        // Act

        let viewModel = makeViewModel(store: store)

        // Assert

        let expected = ContributionAnalyticsViewModel.State(selectedPeriod: .init(type: .month, anchor: now))
        #expect(viewModel.state == expected)
        #expect(viewModel.isLatestPeriod)
    }

    @Test("貢献度が変わったと伝えると、表示している期間で集計し直す")
    func contributionChangedCalculatesAnalytics() async {
        // Arrange

        let store = await makeLoadedStore(items: [januaryItem])
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, tasks: tasks)

        // Act

        viewModel.send(.contributionChanged)
        await tasks.waitUntilIdle()

        // Assert

        let period = DisplayPointPeriod(type: .month, anchor: now)
        let expected = await ContributionAnalyticsViewModel.State(
            selectedPeriod: period,
            analytics: makeAnalytics(store: store, period: period)
        )
        #expect(viewModel.state == expected)
    }

    @Test("前の期間へ戻ると、1期間前を表示して集計し直す")
    func previousPeriodTappedShiftsPeriod() async {
        // Arrange

        let store = await makeLoadedStore(items: [januaryItem])
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, tasks: tasks)
        viewModel.send(.contributionChanged)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.previousPeriodTapped)
        await tasks.waitUntilIdle()

        // Assert

        let period = DisplayPointPeriod(type: .month, anchor: .previewDate(year: 2025, month: 12, day: 15, hour: 12))
        let expected = await ContributionAnalyticsViewModel.State(
            selectedPeriod: period,
            analytics: makeAnalytics(store: store, period: period)
        )
        #expect(viewModel.state == expected)
        #expect(!viewModel.isLatestPeriod)
    }

    @Test("直近の期間を表示しているときは、次の期間へ進めない")
    func nextPeriodTappedIsIgnoredAtLatestPeriod() async {
        // Arrange

        let store = await makeLoadedStore(items: [januaryItem])
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, tasks: tasks)

        // Act

        viewModel.send(.nextPeriodTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected = ContributionAnalyticsViewModel.State(selectedPeriod: .init(type: .month, anchor: now))
        #expect(viewModel.state == expected)
    }

    @Test("次の期間が今日より先にはみ出すときは、今日を基準日にした直近の期間で止める")
    func nextPeriodTappedClampsToNow() async {
        // Arrange

        let store = await makeLoadedStore(items: [januaryItem])
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, tasks: tasks)
        // 1週間前を基準日にしてから月の表示に切り替え、1ヶ月進めると今日を越えるようにする
        viewModel.send(.periodTypeSelected(.week))
        viewModel.send(.previousPeriodTapped)
        viewModel.send(.periodTypeSelected(.month))
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.nextPeriodTapped)
        await tasks.waitUntilIdle()

        // Assert

        let period = DisplayPointPeriod(type: .month, anchor: now)
        let expected = await ContributionAnalyticsViewModel.State(
            selectedPeriod: period,
            analytics: makeAnalytics(store: store, period: period)
        )
        #expect(viewModel.state == expected)
        #expect(viewModel.isLatestPeriod)
    }

    @Test("「直近のデータがある期間を表示」を押すと、家事を達成した最新の日を基準日にする")
    func latestAchievedPeriodTappedMovesToLatestAchievedDate() async {
        // Arrange

        let store = await makeLoadedStore(items: [januaryItem])
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, tasks: tasks)
        viewModel.send(.periodTypeSelected(.week))
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.latestAchievedPeriodTapped)
        await tasks.waitUntilIdle()

        // Assert

        let period = DisplayPointPeriod(type: .week, anchor: .previewDate(year: 2026, month: 1, day: 10))
        let expected = await ContributionAnalyticsViewModel.State(
            selectedPeriod: period,
            analytics: makeAnalytics(store: store, period: period)
        )
        #expect(viewModel.state == expected)
    }

    @Test("集計を終えて期間中に記録が無いときだけ、「直近のデータがある期間を表示」を出す")
    func showsLatestAchievedPeriodButtonOnlyWhenEmpty() async {
        // Arrange

        let store = await makeLoadedStore(items: [januaryItem])
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, tasks: tasks)
        let beforeCalculation = viewModel.showsLatestAchievedPeriodButton
        viewModel.send(.contributionChanged)
        await tasks.waitUntilIdle()
        let withRecords = viewModel.showsLatestAchievedPeriodButton

        // Act

        // 記録の無い前の月へ戻る
        viewModel.send(.previousPeriodTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(!beforeCalculation)
        #expect(!withRecords)
        #expect(viewModel.showsLatestAchievedPeriodButton)
    }

    @Test("家事を達成した記録が無ければ、「直近のデータがある期間を表示」を押しても期間を変えない")
    func latestAchievedPeriodTappedIsIgnoredWithoutRecords() async {
        // Arrange

        let store = await makeLoadedStore(items: [])
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, tasks: tasks)

        // Act

        viewModel.send(.latestAchievedPeriodTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected = ContributionAnalyticsViewModel.State(selectedPeriod: .init(type: .month, anchor: now))
        #expect(viewModel.state == expected)
    }

    @Test("プレミアムプランなら、取得済みより前の期間へ戻ると不足分をフェッチしてから集計する")
    func previousPeriodTappedFetchesOlderItemsForPremium() async {
        // Arrange

        let decemberItem = HouseworkItem.makeForTest(
            id: "december",
            indexedDate: .previewDate(year: 2025, month: 12, day: 20),
            point: 20,
            state: .completed,
            executorId: "partner"
        )
        let store = await makeLoadedStore(items: [januaryItem], olderItems: [decemberItem])
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, isPremium: true, tasks: tasks)
        viewModel.send(.contributionChanged)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.previousPeriodTapped)
        await tasks.waitUntilIdle()

        // Assert

        let period = DisplayPointPeriod(type: .month, anchor: .previewDate(year: 2025, month: 12, day: 15, hour: 12))
        let expectedAnalytics = await ContributionAnalytics.make(
            contribution: .makeForTest(
                list: [
                    "own": [.init(indexedDay: .previewDate(year: 2026, month: 1, day: 10), point: .init(value: 30))],
                    "partner": [.init(
                        indexedDay: .previewDate(year: 2025, month: 12, day: 20),
                        point: .init(value: 20)
                    )],
                ],
                calendar: calendar
            ),
            members: members,
            displayPeriod: period,
            calendar: calendar
        )
        #expect(viewModel.state == .init(selectedPeriod: period, analytics: expectedAnalytics))
    }

    @Test("基準日を変えずに種別を変えたときも、追加でフェッチした家事を入れて集計し直す")
    func periodTypeSelectedRecalculatesWithFetchedItems() async {
        // Arrange

        let decemberItem = HouseworkItem.makeForTest(
            id: "december",
            indexedDate: .previewDate(year: 2025, month: 12, day: 20),
            point: 20,
            state: .completed,
            executorId: "partner"
        )
        let store = await makeLoadedStore(items: [januaryItem], olderItems: [decemberItem])
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, isPremium: true, tasks: tasks)
        viewModel.send(.contributionChanged)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.periodTypeSelected(.year))
        await tasks.waitUntilIdle()

        // Assert

        let period = DisplayPointPeriod(type: .year, anchor: now)
        let expectedAnalytics = await ContributionAnalytics.make(
            contribution: .makeForTest(
                list: [
                    "own": [.init(indexedDay: .previewDate(year: 2026, month: 1, day: 10), point: .init(value: 30))],
                    "partner": [.init(
                        indexedDay: .previewDate(year: 2025, month: 12, day: 20),
                        point: .init(value: 20)
                    )],
                ],
                calendar: calendar
            ),
            members: members,
            displayPeriod: period,
            calendar: calendar
        )
        #expect(viewModel.state == .init(selectedPeriod: period, analytics: expectedAnalytics))
    }

    @Test("無料プランで閲覧できる期間より前へ戻ると、フェッチせず保存期間を超えたと判定する")
    func previousPeriodTappedBeyondStoragePeriodForFree() async {
        // Arrange

        let fetchCount = TestBox(value: 0)
        let store = await makeLoadedStore(items: [januaryItem], onFetch: { fetchCount.value += 1 })
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, tasks: tasks)
        viewModel.send(.periodTypeSelected(.year))
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.previousPeriodTapped)
        await tasks.waitUntilIdle()

        // Assert

        let period = DisplayPointPeriod(type: .year, anchor: .previewDate(year: 2025, month: 1, day: 15, hour: 12))
        let expected = await ContributionAnalyticsViewModel.State(
            selectedPeriod: period,
            analytics: makeAnalytics(store: store, period: period)
        )
        #expect(viewModel.state == expected)
        #expect(viewModel.isOverStoragePeriod)
        #expect(fetchCount.value == 0)
    }

    @Test("画面が出た直後の集計を終える前に期間を変えても、変えた後の期間の集計を出す")
    func periodChangedBeforeFirstCalculationShowsSelectedPeriod() async {
        // Arrange

        let store = await makeLoadedStore(items: [januaryItem])
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, tasks: tasks)
        viewModel.send(.contributionChanged)

        // Act

        viewModel.send(.previousPeriodTapped)
        await tasks.waitUntilIdle()

        // Assert

        let period = DisplayPointPeriod(type: .month, anchor: .previewDate(year: 2025, month: 12, day: 15, hour: 12))
        let expected = await ContributionAnalyticsViewModel.State(
            selectedPeriod: period,
            analytics: makeAnalytics(store: store, period: period)
        )
        #expect(viewModel.state == expected)
    }

    @Test("閉じた後に終わった集計は反映しない")
    func closeDiscardsLaterResults() async {
        // Arrange

        let store = await makeLoadedStore(items: [januaryItem])
        let tasks = TaskTracker()
        let viewModel = makeViewModel(store: store, tasks: tasks)
        viewModel.send(.contributionChanged)

        // Act

        viewModel.close()
        await tasks.waitUntilIdle()

        // Assert

        let expected = ContributionAnalyticsViewModel.State(selectedPeriod: .init(type: .month, anchor: now))
        #expect(viewModel.state == expected)
        #expect(viewModel.isClosed)
    }

}

private extension ContributionAnalyticsViewModelTest {

    func makeContext(isPremium: Bool = false) -> ContributionAnalyticsViewModel.Context {
        .init(now: now, members: members, account: account, isPremium: isPremium, isAdsEnabled: true)
    }

    func makeViewModel(
        store: ContributionStore,
        isPremium: Bool = false,
        analyticsClient: AnalyticsClient = .init(),
        tasks: TaskTracker = TaskTracker()
    ) -> ContributionAnalyticsViewModel {
        ContributionAnalyticsViewModel(
            context: makeContext(isPremium: isPremium),
            contributionStore: store,
            analyticsClient: analyticsClient,
            calendar: calendar,
            tasks: tasks
        )
    }

    /// 1/1〜今日を取得済みにし、`items`を反映した`ContributionStore`を作る。`olderItems`は追加フェッチで返す
    func makeLoadedStore(
        items: [HouseworkItem],
        olderItems: [HouseworkItem] = [],
        onFetch: (@Sendable () -> Void)? = nil
    ) async -> ContributionStore {
        let store = ContributionStore.makeForTest(
            items: items,
            fetchedRange: Date.previewDate(year: 2026, month: 1, day: 1) ... now,
            calendar: calendar,
            olderItems: olderItems,
            onFetch: onFetch
        )
        await store.waitUntilLoaded()
        return store
    }

    /// 期間の集計はHometeModelの`ContributionAnalytics`で確かめているので、ここではStoreの貢献度と期間を渡したことを確かめる
    func makeAnalytics(store: ContributionStore, period: DisplayPointPeriod) async -> ContributionAnalytics {
        await ContributionAnalytics.make(
            contribution: store.contiribution,
            members: members,
            displayPeriod: period,
            calendar: calendar
        )
    }

}
