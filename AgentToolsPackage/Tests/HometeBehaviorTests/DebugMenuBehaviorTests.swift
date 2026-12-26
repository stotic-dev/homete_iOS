//
//  DebugMenuBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

private typealias Expected = DebugMenuExpectations

/// 設定画面のデバッグメニュー。端末・サーバーに頼んだことは代役が数える
@MainActor
@Suite(.supported(by: .debugMenu))
struct DebugMenuBehaviorTests {

    @Test("開くと、アプリの評価の記録と、押せるボタンを出す")
    func open() async throws {
        // Act

        let driver = try await BehaviorDriver(.debugMenu)

        // Assert

        #expect(driver.snapshot == Expected.menuScreen())
    }

    // MARK: - 全画面

    @Test("全画面で出す画面のボタンを押すと、その画面を出し、閉じるだけを押せる", arguments: [
        ("openOnboarding", "onboarding"),
        ("openCohabitantRegistration", "cohabitantRegistration"),
        ("openPaywall", "paywall"),
    ])
    func openCover(action: String, cover: String) async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenu)

        // Act

        try driver.perform(action)

        // Assert

        #expect(driver.snapshot == AppSnapshot(
            currentScreen: .debugMenuFullScreen,
            availableActions: [Expected.closeCover],
            debugMenu: .init(cover: cover, appReview: Expected.savedAppReview)
        ))
    }

    @Test("全画面で出した画面を閉じると、デバッグメニューに戻る")
    func closeCover() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenu)
        try driver.perform("openPaywall")

        // Act

        try driver.perform("closeCover")

        // Assert

        #expect(driver.snapshot == Expected.menuScreen())
    }

    // MARK: - 端末に頼むこと

    @Test("チュートリアル・Live Activityのボタンを押すと、端末に頼む", arguments: [
        ("startRegistrationTutorial", DebugMenuSnapshot.Effects(startedRegistrationTutorialCount: 1)),
        ("resetScreenTutorials", .init(resetScreenTutorials: ["register_housework", "housework_template"])),
        ("startLiveActivity", .init(startedLiveActivityCount: 1)),
        ("endLiveActivity", .init(endedLiveActivityCount: 1)),
    ])
    func deviceEffect(action: String, effects: DebugMenuSnapshot.Effects) async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenu)

        // Act

        try await driver.performAndSettle(action)

        // Assert

        #expect(driver.snapshot == Expected.menuScreen(.init(appReview: Expected.savedAppReview, effects: effects)))
    }

    @Test("Live Activityを開始できなければ、アラートを出す")
    func startLiveActivityFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenuFails)

        // Act

        try await driver.performAndSettle("startLiveActivity")

        // Assert

        #expect(driver.snapshot == Expected.alertScreen("liveActivityFailed", message: "noNetwork"))
    }

    // MARK: - アプリ評価

    @Test("アプリの評価を出せる状態にすると、きっかけに合わせて記録を整える", arguments: [
        ("purchase", DebugMenuSnapshot.AppReview(
            receivedThanksCount: 3,
            usedDays: 5,
            requestedTriggers: [],
            hasRequested: false
        )),
        ("thanks_count", .init(
            receivedThanksCount: 9,
            usedDays: 5,
            requestedTriggers: ["purchase"],
            hasRequested: false
        )),
        // 使い始めてから2週間経った扱いにする
        ("thanks_after_two_weeks", .init(
            receivedThanksCount: 0,
            usedDays: 14,
            requestedTriggers: ["purchase"],
            hasRequested: false
        )),
    ])
    func prepareAppReview(trigger: String, appReview: DebugMenuSnapshot.AppReview) async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenu)

        // Act

        try driver.perform("prepareAppReview", ["trigger": trigger])

        // Assert

        #expect(driver.snapshot == Expected.menuScreen(.init(appReview: appReview)))
    }

    @Test("アプリの評価の記録をリセットすると、今日から使い始めた記録にする")
    func resetAppReview() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenu)

        // Act

        try driver.perform("resetAppReview")

        // Assert

        #expect(driver.snapshot == Expected.menuScreen(.init(
            appReview: .init(receivedThanksCount: 0, usedDays: 0, requestedTriggers: [], hasRequested: false)
        )))
    }

    @Test("きっかけがどれでもなければ、引数の誤りを返す")
    func invalidTrigger() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenu)

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("prepareAppReview", ["trigger": "unknown"])
        }

        // Assert

        #expect(error == IntrospectionError(
            code: .invalidArguments,
            message: "trigger は [\"purchase\", \"thanks_count\", \"thanks_after_two_weeks\"] のどれかです"
        ))
    }

    // MARK: - ログイン情報の失効

    @Test("ログイン情報を失効させると、結果をアラートで出す", arguments: [
        ("revoke", "revoked"),
        // 失効させた後はトークンを取り直せず、ログイン画面に戻る
        ("revokeAndRefresh", "refreshFailed"),
    ])
    func revoke(action: String, alert: String) async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenu)

        // Act

        try await driver.performAndSettle(action)

        // Assert

        #expect(driver.snapshot == Expected.alertScreen(alert, effects: .init(revokedCount: 1)))
    }

    @Test("ログイン情報を失効させられなければ、失敗をアラートで出す")
    func revokeFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenuFails)

        // Act

        try await driver.performAndSettle("revokeAndRefresh")

        // Assert

        #expect(driver.snapshot == Expected.alertScreen("revokeFailed", message: "noNetwork"))
    }

    @Test("アラートで「OK」を押すと、デバッグメニューに戻る")
    func closeAlert() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenu)
        try await driver.performAndSettle("revoke")

        // Act

        try driver.perform("closeAlert")

        // Assert

        #expect(driver.snapshot == Expected.menuScreen(.init(
            appReview: Expected.savedAppReview,
            effects: .init(revokedCount: 1)
        )))
    }

    // MARK: - 退会してはじめから試す

    @Test("「退会して、はじめから試す」を押すと、確認のアラートを出す")
    func resetAllData() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenu)

        // Act

        try driver.perform("resetAllData")

        // Assert

        #expect(driver.snapshot == Expected.alertScreen(
            "resetConfirm",
            actions: [Expected.confirmReset, Expected.cancel]
        ))
    }

    @Test("退会の確認を閉じると、何もせずデバッグメニューに戻る")
    func cancelReset() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenu)
        try driver.perform("resetAllData")

        // Act

        try driver.perform("cancel")

        // Assert

        #expect(driver.snapshot == Expected.menuScreen())
    }

    @Test("確認で「消す」を押すと、退会してから端末のデータを消す")
    func confirmReset() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenu)
        try driver.perform("resetAllData")

        // Act

        try await driver.performAndSettle("confirmReset")

        // Assert

        #expect(driver.snapshot == Expected.menuScreen(.init(
            appReview: Expected.savedAppReview,
            effects: .init(deletedAccountCount: 1, removedLocalDataCount: 1)
        )))
    }

    @Test("退会できなければ、端末のデータを残してアラートを出す")
    func confirmResetFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.debugMenuFails)
        try driver.perform("resetAllData")

        // Act

        try await driver.performAndSettle("confirmReset")

        // Assert

        #expect(driver.snapshot == Expected.alertScreen("resetFailed", message: "noNetwork"))
    }

}
