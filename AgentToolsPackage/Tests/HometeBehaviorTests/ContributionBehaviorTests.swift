//
//  ContributionBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

@MainActor
struct ContributionBehaviorTests {

    /// 今月（今日）の自分の洗濯10ptと、パートナーの料理30pt
    private let thisMonthSummary = ContributionSummarySnapshot(members: [
        .init(userId: "own", point: 10, achievedCount: 1),
        .init(
            userId: "partner",
            point: 30,
            achievedCount: 1,
            profileImageStoragePath: "Account/partner/ProfileImages/partner.jpg"
        ),
    ])
    /// 最初に表示する直近1ヶ月（2025/12/2〜2026/1/1）の集計
    private let latestMonthAnalytics = ContributionAnalyticsSnapshot.Analytics(
        isEmpty: false,
        pointRanking: [.init(rank: 1, userId: "partner", total: 30), .init(rank: 2, userId: "own", total: 10)],
        achievementRanking: [.init(rank: 1, userId: "own", total: 1), .init(rank: 2, userId: "partner", total: 1)]
    )
    /// 記録の無い期間の集計
    private let emptyAnalytics = ContributionAnalyticsSnapshot.Analytics(
        isEmpty: true,
        pointRanking: [.init(rank: 1, userId: "own", total: 0), .init(rank: 2, userId: "partner", total: 0)],
        achievementRanking: [.init(rank: 1, userId: "own", total: 0), .init(rank: 2, userId: "partner", total: 0)]
    )

    @Test("今月の記録をメンバーごとに集計し、「もっと詳しく見る」を押せる")
    func summaryShowsThisMonth() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.contribution)

        // Act

        await driver.introspector.settle()

        // Assert

        let expected = contributionDashboard(
            currentScreen: .dashboard,
            availableActions: contributionSummaryActions,
            contributionSummary: thisMonthSummary
        )
        #expect(driver.snapshot == expected)
    }

    @Test("「もっと詳しく見る」を押すと、直近1ヶ月の分析画面を出し、次の期間へは進めない")
    func showAnalyticsPresentsLatestMonth() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.contribution)
        await driver.introspector.settle()

        // Act

        try await driver.performAndSettle("showAnalytics")

        // Assert

        let expected = contributionDashboard(
            currentScreen: .contributionAnalytics,
            availableActions: contributionAnalyticsActions(isLatestPeriod: true, isShowAd: true),
            contributionSummary: thisMonthSummary,
            contributionAnalytics: .init(
                periodType: "month",
                periodStart: "2025-12-02",
                periodEnd: "2026-01-01",
                isLatestPeriod: true,
                isOverStoragePeriod: false,
                isShowAd: true,
                analytics: latestMonthAnalytics
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("前の月へ戻ると、起動時に取得していない40日前の家事をフェッチして集計する")
    func showPreviousPeriodFetchesOlderItems() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.contribution)
        await driver.introspector.settle()
        try await driver.performAndSettle("showAnalytics")

        // Act

        try await driver.performAndSettle("showPreviousPeriod")

        // Assert

        let expected = contributionDashboard(
            currentScreen: .contributionAnalytics,
            availableActions: contributionAnalyticsActions(isLatestPeriod: false, isShowAd: true),
            contributionSummary: thisMonthSummary,
            contributionAnalytics: .init(
                periodType: "month",
                periodStart: "2025-11-02",
                periodEnd: "2025-12-01",
                isLatestPeriod: false,
                isOverStoragePeriod: false,
                isShowAd: true,
                analytics: .init(
                    isEmpty: false,
                    pointRanking: [
                        .init(rank: 1, userId: "own", total: 20),
                        .init(rank: 2, userId: "partner", total: 0),
                    ],
                    achievementRanking: [
                        .init(rank: 1, userId: "own", total: 1),
                        .init(rank: 2, userId: "partner", total: 0),
                    ]
                )
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("記録の無い月で「直近のデータがある期間を表示」を押すと、今日を基準日にした直近1ヶ月へ戻る")
    func showLatestAchievedPeriodReturnsToLatest() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.contribution)
        await driver.introspector.settle()
        try await driver.performAndSettle("showAnalytics")
        try await driver.performAndSettle("showPreviousPeriod")
        try await driver.performAndSettle("showPreviousPeriod")
        let emptyMonth = driver.snapshot

        // Act

        try await driver.performAndSettle("showLatestAchievedPeriod")

        // Assert

        #expect(emptyMonth == contributionDashboard(
            currentScreen: .contributionAnalytics,
            availableActions: contributionAnalyticsActions(
                isLatestPeriod: false,
                isShowAd: true,
                showsLatestAchievedPeriodButton: true
            ),
            contributionSummary: thisMonthSummary,
            contributionAnalytics: .init(
                periodType: "month",
                periodStart: "2025-10-02",
                periodEnd: "2025-11-01",
                isLatestPeriod: false,
                isOverStoragePeriod: false,
                isShowAd: true,
                analytics: emptyAnalytics
            )
        ))
        #expect(driver.snapshot == contributionDashboard(
            currentScreen: .contributionAnalytics,
            availableActions: contributionAnalyticsActions(isLatestPeriod: true, isShowAd: true),
            contributionSummary: thisMonthSummary,
            contributionAnalytics: .init(
                periodType: "month",
                periodStart: "2025-12-02",
                periodEnd: "2026-01-01",
                isLatestPeriod: true,
                isOverStoragePeriod: false,
                isShowAd: true,
                analytics: latestMonthAnalytics
            )
        ))
    }

    @Test("無料プランで保存期間より前へ戻ると案内を出し、プレミアムプランへ進むと保存期間の導線でペイウォールを出す")
    func overStoragePeriodShowsPaywall() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.contribution)
        await driver.introspector.settle()
        try await driver.performAndSettle("showAnalytics")
        for _ in 0 ..< 3 {
            try await driver.performAndSettle("showPreviousPeriod")
        }

        // Act

        try await driver.performAndSettle("showPremium")

        // Assert

        let expected = contributionDashboard(
            currentScreen: .contributionAnalytics,
            availableActions: [ActionDescriptor(name: "closePaywall", summary: "ペイウォールを閉じる")],
            contributionSummary: thisMonthSummary,
            contributionAnalytics: .init(
                periodType: "month",
                periodStart: "2025-09-02",
                periodEnd: "2025-10-01",
                isLatestPeriod: false,
                isOverStoragePeriod: true,
                isShowAd: true,
                analytics: emptyAnalytics,
                isPresentedPaywall: true,
                paywallStep: "contribution_storage_limit"
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("プレミアムプランで年の表示にすると、半年前の家事までフェッチして集計し、広告は出さない")
    func premiumYearIncludesHalfYearAgo() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.contributionPremium)
        await driver.introspector.settle()
        try await driver.performAndSettle("showAnalytics")

        // Act

        try await driver.performAndSettle("selectPeriodType", ["type": "year"])

        // Assert

        let expected = contributionDashboard(
            currentScreen: .contributionAnalytics,
            availableActions: contributionAnalyticsActions(isLatestPeriod: true, isShowAd: false),
            contributionSummary: thisMonthSummary,
            contributionAnalytics: .init(
                periodType: "year",
                periodStart: "2025-02-01",
                periodEnd: "2026-01-01",
                isLatestPeriod: true,
                isOverStoragePeriod: false,
                isShowAd: false,
                analytics: .init(
                    isEmpty: false,
                    pointRanking: [
                        .init(rank: 1, userId: "partner", total: 45),
                        .init(rank: 2, userId: "own", total: 30),
                    ],
                    achievementRanking: [
                        .init(rank: 1, userId: "own", total: 2),
                        .init(rank: 2, userId: "partner", total: 2),
                    ]
                )
            ),
            isPremium: true
        )
        #expect(driver.snapshot == expected)
    }

    @Test("戻るボタンを押すと、分析画面を閉じてサマリーカードに戻る")
    func backReturnsToSummary() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.contribution)
        await driver.introspector.settle()
        try await driver.performAndSettle("showAnalytics")

        // Act

        try await driver.performAndSettle("back")

        // Assert

        let expected = contributionDashboard(
            currentScreen: .dashboard,
            availableActions: contributionSummaryActions,
            contributionSummary: thisMonthSummary
        )
        #expect(driver.snapshot == expected)
    }

    @Test("直近の期間を表示しているときは、次の期間へ進む操作を受け付けない")
    func showNextPeriodIsNotAvailableAtLatest() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.contribution)
        await driver.introspector.settle()
        try await driver.performAndSettle("showAnalytics")

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("showNextPeriod")
        }

        // Assert

        let expected = IntrospectionError(
            code: .actionNotAvailable,
            message: "showNextPeriod は今の画面（contributionAnalytics）では実行できません"
        )
        #expect(error == expected)
    }

}

/// ダッシュボードで、今月の記録があり、今日の家事をすべて終えているときに実行できる操作（無料プラン・テンプレート無し）
private let contributionSummaryActions = [
    DashboardExpectations.openThanksAction,
    ActionDescriptor(name: "removeAds", summary: "広告の下の「広告を消す」を押す（ペイウォールを出す）"),
    ActionDescriptor(
        name: "openHouseworkTemplate",
        summary: "家事テンプレートを勧めるバナーを押す（家事テンプレートの画面を出す）"
    ),
    ActionDescriptor(name: "showAnalytics", summary: "「もっと詳しく見る」を押す（分析画面を出す）"),
]

/// 貢献度のシナリオの、ダッシュボードの状態
///
/// 今日の家事（洗濯・料理）はどちらも終えていて、やり残している家事は無い（今日より前は読み込まずに始める）
/// - Parameter isPremium: プレミアムプランのシナリオか。プレミアムでは広告を出さない
private func contributionDashboard(
    currentScreen: ScreenName,
    availableActions: [ActionDescriptor],
    contributionSummary: ContributionSummarySnapshot,
    contributionAnalytics: ContributionAnalyticsSnapshot? = nil,
    isPremium: Bool = false
) -> AppSnapshot {
    AppSnapshot(
        currentScreen: currentScreen,
        availableActions: availableActions,
        todayHousework: .init(incomplete: [], completedCount: 2, totalCount: 2),
        contributionSummary: contributionSummary,
        contributionAnalytics: contributionAnalytics,
        dashboard: .init(showsAdvertisement: !isPremium, showsTemplateBanner: true),
        pastIncompleteHousework: .init(sections: []),
        encouragement: DashboardExpectations.encouragementAtStart
    )
}

/// 貢献度の分析画面で、ペイウォールを出していないときに実行できる操作
/// - Parameters:
///   - isLatestPeriod: 今日を基準日にした直近の期間か。直近なら次の期間へは進めない
///   - isShowAd: 広告を出しているか
///   - showsLatestAchievedPeriodButton: 記録が無く、「直近のデータがある期間を表示」を出しているか
///   - isOverStoragePeriod: 保存期間を超え、プレミアムプランの案内を出しているか
@MainActor
private func contributionAnalyticsActions(
    isLatestPeriod: Bool,
    isShowAd: Bool,
    showsLatestAchievedPeriodButton: Bool = false,
    isOverStoragePeriod: Bool = false
) -> [ActionDescriptor] {
    var actions = [
        ActionDescriptor(
            name: "selectPeriodType",
            summary: "表示する期間の種別を選ぶ（week・month・year）",
            arguments: ["type"]
        ),
        ActionDescriptor(name: "showPreviousPeriod", summary: "前の期間へ戻るボタンを押す"),
    ]
    if !isLatestPeriod {
        actions.append(ActionDescriptor(name: "showNextPeriod", summary: "次の期間へ進むボタンを押す"))
    }
    if showsLatestAchievedPeriodButton {
        actions.append(ActionDescriptor(name: "showLatestAchievedPeriod", summary: "「直近のデータがある期間を表示」を押す"))
    }
    if isOverStoragePeriod {
        actions.append(ActionDescriptor(name: "showPremium", summary: "保存期間の案内でプレミアムプランへのボタンを押す"))
    }
    if isShowAd {
        actions.append(ActionDescriptor(name: "removeAds", summary: "広告の「広告を非表示にする」を押す"))
    }
    actions.append(ActionDescriptor(name: "back", summary: "戻るボタンを押す（サマリーカードへ戻る）"))
    return actions
}
