//
//  AppTabVisibilityBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 見えている画面が変わったとき、隠れた画面・出た画面に出入りを伝える（iOSの`onDisappear`・`onAppear`。doc/adr/0086）
///
/// 届いたありがとうは、ダッシュボードが出た回ごとに数え、1日3回まで出す。起動して1回目、タブを往復するたび・
/// 招待の参加画面（全画面）を開いて閉じるたびに1回ずつ数える
@MainActor
@Suite(.supported(by: .launchThanksReceived), .tearsDownScenarios)
struct AppTabVisibilityBehaviorTests {

    @Test("家事のタブから2回目に戻ると、ダッシュボードが出た3回目として届いたありがとうをまだ出す")
    func thirdAppearanceStillShowsReceivedThanks() async throws {
        // Arrange

        let driver = try await settledDriver(roundTrips: 1)
        try await driver.performAndSettle("selectAppTab", ["tab": "homework"])

        // Act

        try await driver.performAndSettle("selectAppTab", ["tab": "dashboard"])

        // Assert

        #expect(driver.snapshot == thanksReceivedHome(receivedThanks: .init(count: 1, senderNames: ["はなこ"])))
    }

    @Test("家事のタブから3回目に戻ると、ダッシュボードが出た4回目で1日の上限を超えるので、届いたありがとうを出さない")
    func fourthAppearanceHidesReceivedThanks() async throws {
        // Arrange

        let driver = try await settledDriver(roundTrips: 2)
        try await driver.performAndSettle("selectAppTab", ["tab": "homework"])

        // Act

        try await driver.performAndSettle("selectAppTab", ["tab": "dashboard"])

        // Assert

        #expect(driver.snapshot == thanksReceivedHome(receivedThanks: nil))
    }

    @Test("招待の参加画面を開いて閉じるのを2回してから3回目を閉じると、ダッシュボードが出た4回目なので、届いたありがとうを出さない")
    func fourthAppearanceAfterJoinCoverHidesReceivedThanks() async throws {
        // Arrange

        let driver = try await settledDriver(joinCoverCycles: 2)
        try await driver.performAndSettle("openJoin")

        // Act

        try await driver.performAndSettle("close")

        // Assert

        #expect(driver.snapshot == thanksReceivedHome(receivedThanks: nil))
    }

    @Test("招待の参加画面を開いて閉じるのを1回してから2回目を閉じると、ダッシュボードが出た3回目なので、届いたありがとうをまだ出す")
    func thirdAppearanceAfterJoinCoverStillShowsReceivedThanks() async throws {
        // Arrange

        let driver = try await settledDriver(joinCoverCycles: 1)
        try await driver.performAndSettle("openJoin")

        // Act

        try await driver.performAndSettle("close")

        // Assert

        #expect(driver.snapshot == thanksReceivedHome(receivedThanks: .init(count: 1, senderNames: ["はなこ"])))
    }

    @Test("分析画面を出したままタブを3回往復してから戻っても、カードは隠れていたので数えず、届いたありがとうを出す")
    func roundTripsOverAnalyticsDoNotCount() async throws {
        // Arrange

        let driver = try await settledDriver(roundTrips: 0)
        try await driver.performAndSettle("showAnalytics")
        for _ in 0 ..< 3 {
            try await driver.performAndSettle("selectAppTab", ["tab": "homework"])
            try await driver.performAndSettle("selectAppTab", ["tab": "dashboard"])
        }

        // Act

        try await driver.performAndSettle("back")

        // Assert

        #expect(driver.snapshot == thanksReceivedHome(receivedThanks: .init(count: 1, senderNames: ["はなこ"])))
    }

}

private extension AppTabVisibilityBehaviorTests {

    /// 起動してから、ダッシュボード → 家事 → ダッシュボードを`roundTrips`回往復した状態
    func settledDriver(roundTrips: Int) async throws -> BehaviorDriver {
        let driver = try await BehaviorDriver(.launchThanksReceived)
        await driver.introspector.settle()
        for _ in 0 ..< roundTrips {
            try await driver.performAndSettle("selectAppTab", ["tab": "homework"])
            try await driver.performAndSettle("selectAppTab", ["tab": "dashboard"])
        }
        return driver
    }

    /// 起動してから、招待の参加画面を開いて閉じるのを`joinCoverCycles`回した状態
    func settledDriver(joinCoverCycles: Int) async throws -> BehaviorDriver {
        let driver = try await settledDriver(roundTrips: 0)
        for _ in 0 ..< joinCoverCycles {
            try await driver.performAndSettle("openJoin")
            try await driver.performAndSettle("close")
        }
        return driver
    }

    func thanksReceivedHome(receivedThanks: EncouragementSnapshot.ReceivedThanks?) -> AppSnapshot {
        // 届いたありがとうを出している間は、×を押せる
        let dismiss = receivedThanks == nil ? [] : [
            ActionDescriptor(name: "dismissReceivedThanks", summary: "届いたありがとうの×を押す（その日は出さない）"),
        ]
        var snapshot = AppSnapshot(
            currentScreen: .dashboard,
            availableActions: dismiss + [
                ActionDescriptor(name: "removeAds", summary: "広告の下の「広告を消す」を押す（ペイウォールを出す）"),
                ActionDescriptor(
                    name: "openHouseworkTemplate",
                    summary: "家事テンプレートを勧めるバナーを押す（家事テンプレートの画面を出す）"
                ),
                ActionDescriptor(name: "showAnalytics", summary: "「もっと詳しく見る」を押す（分析画面を出す）"),
                AppTabExpectations.selectAppTab,
                AppTabExpectations.openJoin,
            ],
            todayHousework: .init(incomplete: [], completedCount: 2, totalCount: 2),
            contributionSummary: .init(members: [
                .init(userId: "own", point: 10, achievedCount: 1),
                .init(
                    userId: "partner",
                    point: 30,
                    achievedCount: 1,
                    profileImageStoragePath: "Account/partner/ProfileImages/partner.jpg"
                ),
            ]),
            dashboard: .init(showsAdvertisement: true, showsTemplateBanner: true),
            pastIncompleteHousework: .init(sections: []),
            encouragement: .init(
                lead: "encouragement",
                comment: "今日も洗濯、おつかれさまです。こつこつ続けていて、すてきですね",
                isGeneratedComment: true,
                receivedThanks: receivedThanks
            ),
            appLaunch: .init(screen: "home", accountId: "own", isAnonymous: false, cohabitantId: "fixture-cohabitant")
        )
        snapshot.appTab = .init(selectedTab: "dashboard")
        return snapshot
    }

}
