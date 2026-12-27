//
//  DashboardBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

@MainActor
struct DashboardBehaviorTests {

    private typealias Expected = DashboardExpectations

    @Test("始めると、読み込みを終え、今日の家事・貢献度のサマリー・昨日のやり残しを出す")
    func startShowsDashboard() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)

        // Act

        await driver.introspector.settle()

        // Assert

        let expected = Expected.dashboard(availableActions: Expected.dashboardActions(isPremium: false))
        #expect(driver.snapshot == expected)
    }

    @Test("プレミアムでテンプレートを登録していれば、広告とテンプレートのバナーを出さない")
    func startShowsDashboardOnPremium() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboardPremium)

        // Act

        await driver.introspector.settle()

        // Assert

        let expected = Expected.dashboard(availableActions: Expected.dashboardActions(isPremium: true), isPremium: true)
        #expect(driver.snapshot == expected)
    }

    @Test("やり残している家事の「完了にする」を押すと、その家事を完了にするシートを出す")
    func completePastPresentsCompletion() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()

        // Act

        try await driver.performAndSettle("completePast", ["id": "trash"])

        // Assert

        var expected = Expected.dashboard(availableActions: completionActions())
        expected.currentScreen = .houseworkComplete
        expected.houseworkComplete = .init(
            houseworkId: "trash",
            title: "ゴミ出し",
            effort: "normal",
            selectableMembers: [.own, .partner],
            executors: [.init(userId: "own", percentage: 100)],
            totalPoint: 5
        )
        #expect(driver.snapshot == expected)
    }

    @Test("やり残している家事を完了にして演出を見せ終えると、シートを閉じ、やり残しから外す。昨日の家事なので今月の貢献度は変わらない")
    func completePastRemovesFromList() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()
        try driver.perform("completePast", ["id": "trash"])
        try await driver.performAndSettle("save")

        // Act

        try await driver.performAndSettle("finishPraise")

        // Assert

        let expected = Expected.dashboard(
            availableActions: Expected.dashboardActions(isPremium: false, hasPastIncomplete: false),
            pastIncompleteHousework: .init(sections: []),
            rowMenuActions: ["laundry": ["complete", "postponeToTomorrow", "remove"]]
        )
        #expect(driver.snapshot == expected)
    }

    @Test("今日の家事を完了にして演出を見せ終えると、今日の家事から外し、今月の貢献度に足す")
    func completeTodayUpdatesContribution() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()
        try driver.perform("complete", ["id": "laundry"])
        try await driver.performAndSettle("save")

        // Act

        try await driver.performAndSettle("finishPraise")

        // Assert

        var expected = Expected.dashboard(
            availableActions: Expected.dashboardActions(isPremium: false, hasTodayIncomplete: false),
            rowMenuActions: ["trash": ["complete", "postponeToToday", "remove"]]
        )
        expected.todayHousework = .init(incomplete: [], completedCount: 2, totalCount: 2)
        expected.contributionSummary = .init(members: [
            .init(userId: "own", point: 10, achievedCount: 1),
            .init(
                userId: "partner",
                point: 30,
                achievedCount: 1,
                profileImageStoragePath: "Account/partner/ProfileImages/partner.jpg"
            ),
        ])
        #expect(driver.snapshot == expected)
    }

    @Test("プレミアムで一覧の末尾までスクロールすると、さらに前のやり残しを読み込んで末尾に足す")
    func scrollToEndLoadsOlderOnPremium() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboardPremium)
        await driver.introspector.settle()

        // Act

        try await driver.performAndSettle("scrollToEnd")

        // Assert

        let expected = Expected.dashboard(
            availableActions: Expected.dashboardActions(isPremium: true),
            isPremium: true,
            pastIncompleteHousework: .init(
                sections: [Expected.yesterdaySection, Expected.fourMonthsAgoSection],
                olderPeriodLoadCount: 1
            ),
            rowMenuActions: Expected.rowMenuActionsAtStart.merging(["window": Expected.windowMenuActions]) { $1 }
        )
        #expect(driver.snapshot == expected)
    }

    @Test("さらに前の期間に家事が無ければ、それより前は読み込まない")
    func scrollToEndReachesEnd() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboardPremium)
        await driver.introspector.settle()
        try await driver.performAndSettle("scrollToEnd")

        // Act

        try await driver.performAndSettle("scrollToEnd")

        // Assert

        let expected = Expected.dashboard(
            availableActions: Expected.dashboardActions(isPremium: true),
            isPremium: true,
            pastIncompleteHousework: .init(
                sections: [Expected.yesterdaySection, Expected.fourMonthsAgoSection],
                olderPeriod: "reachedEnd",
                olderPeriodLoadCount: 1
            ),
            rowMenuActions: Expected.rowMenuActionsAtStart.merging(["window": Expected.windowMenuActions]) { $1 }
        )
        #expect(driver.snapshot == expected)
    }

    @Test("無料プランでは、一覧の末尾までスクロールしても読み込まない")
    func scrollToEndIgnoredOnFree() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()

        // Act

        try await driver.performAndSettle("scrollToEnd")

        // Assert

        let expected = Expected.dashboard(availableActions: Expected.dashboardActions(isPremium: false))
        #expect(driver.snapshot == expected)
    }

    @Test("「広告を消す」を押すと、ペイウォールを出し、閉じるまでほかの操作はできない")
    func removeAdsPresentsPaywall() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()

        // Act

        try await driver.performAndSettle("removeAds")

        // Assert

        let expected = Expected.dashboard(
            availableActions: [ActionDescriptor(name: "closePaywall", summary: "ペイウォールを閉じる")],
            dashboard: .init(
                showsAdvertisement: true,
                showsTemplateBanner: true,
                isShowingPaywall: true,
                rowMenuActions: Expected.rowMenuActionsAtStart
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("ペイウォールを閉じると、ダッシュボードの操作に戻る")
    func closePaywallReturnsToDashboard() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()
        try await driver.performAndSettle("removeAds")

        // Act

        try await driver.performAndSettle("closePaywall")

        // Assert

        let expected = Expected.dashboard(availableActions: Expected.dashboardActions(isPremium: false))
        #expect(driver.snapshot == expected)
    }

    @Test("テンプレートのバナーを押すと、家事テンプレートの画面を出し、閉じるまでほかの操作はできない")
    func openHouseworkTemplatePresentsTemplate() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()

        // Act

        try await driver.performAndSettle("openHouseworkTemplate")

        // Assert

        let expected = Expected.dashboard(
            availableActions: [
                ActionDescriptor(name: "closeHouseworkTemplate", summary: "家事テンプレートの画面を閉じる"),
            ],
            dashboard: .init(
                showsAdvertisement: true,
                showsTemplateBanner: true,
                isShowingHouseworkTemplate: true,
                rowMenuActions: Expected.rowMenuActionsAtStart
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("家事テンプレートの画面を閉じると、ダッシュボードの操作に戻る")
    func closeHouseworkTemplateReturnsToDashboard() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()
        try await driver.performAndSettle("openHouseworkTemplate")

        // Act

        try await driver.performAndSettle("closeHouseworkTemplate")

        // Assert

        let expected = Expected.dashboard(availableActions: Expected.dashboardActions(isPremium: false))
        #expect(driver.snapshot == expected)
    }

    @Test(
        "グループの購読に失敗すると、中身の代わりにエラーを出し、「再読み込み」だけを押せる",
        .supported(by: .dashboardLoadFailsOnce)
    )
    func loadFailureShowsRetry() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboardLoadFailsOnce)

        // Act

        await driver.introspector.settle()

        // Assert

        let expected = Expected.dashboard(
            availableActions: [ActionDescriptor(name: "retry", summary: "読み込みに失敗したときの「再読み込み」を押す")],
            dashboard: .init(
                showsAdvertisement: true,
                showsTemplateBanner: true,
                loadFailure: "noNetwork",
                rowMenuActions: Expected.rowMenuActionsAtStart
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("「再読み込み」で購読し直せると、エラーを消してダッシュボードを出す", .supported(by: .dashboardLoadFailsOnce))
    func retryShowsDashboard() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboardLoadFailsOnce)
        await driver.introspector.settle()

        // Act

        try await driver.performAndSettle("retry")

        // Assert

        let expected = Expected.dashboard(availableActions: Expected.dashboardActions(isPremium: false))
        #expect(driver.snapshot == expected)
    }

}
