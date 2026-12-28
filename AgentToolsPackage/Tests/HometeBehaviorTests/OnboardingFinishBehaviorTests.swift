//
//  OnboardingFinishBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// オンボーディングの終わりのほう（通知の案内・特典の説明）と、全ステップを終えてログイン状態に入るところ
@MainActor
@Suite(.supported(by: .onboarding), .tearsDownScenarios)
struct OnboardingFinishBehaviorTests {

    private typealias Expect = OnboardingExpectations

    private static let appleAuth = AuthSnapshot(accountId: "own", isAnonymous: false)
    private static let appleSteps = ["registration", "partnerRegistration", "premiumIntroduction"]

    @Test("通知の案内で「通知をオンにする」を押すと、権限をリクエストして特典の説明へ進む")
    func enableNotification() async throws {
        // Arrange

        let driver = try await settledDriver(.onboarding)
        try await driver.performAndSettle("register", ["name": "たろう"])
        try await driver.performAndSettle("later")

        // Act

        try await driver.performAndSettle("enableNotification")

        // Assert

        let expected = Expect.screen(
            .premiumIntroduction,
            actions: Expect.premiumActions,
            onboarding: .init(
                step: "premiumIntroduction",
                steps: Expect.stepsWithoutLink,
                registeredAccountId: "anonymous"
            ),
            premiumIntroduction: .init()
        )
        #expect(driver.snapshot == expected)
    }

    @Test("「プランを見る」を押すと、Paywallを出す")
    func showPaywall() async throws {
        // Arrange

        let driver = try await premiumDriver()

        // Act

        try await driver.performAndSettle("showPaywall")

        // Assert

        let expected = Expect.screen(
            .onboardingPaywall,
            actions: [Expect.closePaywall],
            onboarding: .init(step: "premiumIntroduction", steps: Self.appleSteps, registeredAccountId: "own"),
            auth: Self.appleAuth,
            premiumIntroduction: .init(isPresentingPaywall: true)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("Paywallを閉じると、最後のステップなので登録したアカウントでログイン状態に入る")
    func closePaywall() async throws {
        // Arrange

        let driver = try await premiumDriver()
        try await driver.performAndSettle("showPaywall")

        // Act

        try await driver.performAndSettle("closePaywall")

        // Assert

        #expect(driver.snapshot == finishedScreen(cohabitantId: nil))
    }

    @Test("P2Pで登録してから全ステップを終えると、グループに参加したアカウントでログイン状態に入る")
    func finishAfterCohabitantRegistration() async throws {
        // Arrange

        let driver = try await settledDriver(.onboardingApple)
        try await driver.performAndSettle("register", ["name": "たろう"])
        try await driver.performAndSettle("nearby")
        try await driver.performAndSettle("closeCohabitantRegistration", ["result": "registered"])

        // Act

        try await driver.performAndSettle("skipPremium")

        // Assert

        #expect(driver.snapshot == finishedScreen(cohabitantId: "fixture-cohabitant-id"))
    }

}

private extension OnboardingFinishBehaviorTests {

    /// iOSでは表示した直後に通知の案内が要るかを確かめるので、それを終えてから始める
    func settledDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
        let driver = try await BehaviorDriver(scenario)
        await driver.introspector.settle()
        return driver
    }

    /// Apple IDでログインして始め、パートナー登録を「あとで」にして特典の説明まで進める
    func premiumDriver() async throws -> BehaviorDriver {
        let driver = try await settledDriver(.onboardingApple)
        try await driver.performAndSettle("register", ["name": "たろう"])
        try await driver.performAndSettle("later")
        return driver
    }

    /// 全ステップを終えた後。iOSではRootViewがホームへ差し替えるので、何も操作できない
    func finishedScreen(cohabitantId: String?) -> AppSnapshot {
        Expect.screen(
            .premiumIntroduction,
            actions: [],
            onboarding: .init(
                step: "premiumIntroduction",
                steps: Self.appleSteps,
                registeredAccountId: "own",
                finished: .init(accountId: "own", isAnonymous: false, cohabitantId: cohabitantId)
            ),
            auth: Self.appleAuth,
            premiumIntroduction: .init()
        )
    }

}
