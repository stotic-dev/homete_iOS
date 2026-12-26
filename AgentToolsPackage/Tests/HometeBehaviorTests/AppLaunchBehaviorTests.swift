//
//  AppLaunchBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// アプリの一番下（RootView）。起動したときの認証・アカウントから、どの画面に入るか
@MainActor
@Suite(.supported(by: .launchSignedOut), .tearsDownScenarios)
struct AppLaunchBehaviorTests {

    private typealias Onboarding = OnboardingExpectations

    // MARK: - 起動して入る画面

    @Test("ホーム・Apple連携・利用を止めている案内では、中身を動かさず入った画面だけを出す", arguments: [
        (Scenario.launchLoggedIn, ScreenName.launchHome, AppLaunchSnapshot(
            screen: "home",
            accountId: "own",
            isAnonymous: false,
            cohabitantId: "fixture-cohabitant"
        )),
        (.launchAccountLinkRequired, .launchAccountLink, .init(
            screen: "accountLink",
            accountId: "anonymous",
            isAnonymous: true,
            cohabitantId: "fixture-cohabitant"
        )),
        (.launchForceUpdate, .launchForceUpdate, .init(screen: "forceUpdate")),
        // 強制アップデートより、メンテナンスを優先する
        (.launchMaintenance, .launchMaintenance, .init(screen: "maintenance")),
    ])
    func launchToScreen(scenario: Scenario, screen: ScreenName, appLaunch: AppLaunchSnapshot) async throws {
        // Act

        let driver = try await settledDriver(scenario)

        // Assert

        #expect(driver.snapshot == AppSnapshot(currentScreen: screen, availableActions: [], appLaunch: appLaunch))
    }

    @Test("サインインしていなければ、説明画面に入り、説明画面の操作を並べる")
    func launchSignedOut() async throws {
        // Act

        let driver = try await settledDriver(.launchSignedOut)

        // Assert

        #expect(driver.snapshot == welcomeScreen())
    }

    @Test("アカウントを取得できなければ、サインアウトして説明画面に戻し、失敗を出す")
    func launchAccountLoadFails() async throws {
        // Act

        let driver = try await settledDriver(.launchAccountLoadFails)

        // Assert

        #expect(driver.snapshot == welcomeScreen(
            actions: [AuthExpectations.dismissError],
            auth: .init(isAnonymous: false),
            welcome: .init(error: "noNetwork")
        ))
    }

    @Test("アカウントを登録していなければ、オンボーディングに入り、ニックネームの登録から始める")
    func launchNotRegistered() async throws {
        // Act

        let driver = try await settledDriver(.launchNotRegistered)

        // Assert

        #expect(driver.snapshot == onboardingScreen(
            .onboardingRegistration,
            actions: [Onboarding.register],
            onboarding: .init(step: "registration", steps: Onboarding.stepsWithoutLink),
            registration: .init()
        ))
    }

    // MARK: - 入った後の遷移

    @Test("説明画面で「はじめる」を押すと、匿名でサインインし、アカウントが無いのでオンボーディングに入る")
    func startFromWelcome() async throws {
        // Arrange

        let driver = try await settledDriver(.launchSignedOut)

        // Act

        try await driver.performAndSettle("start")

        // Assert

        #expect(driver.snapshot == onboardingScreen(
            .onboardingRegistration,
            actions: [Onboarding.register],
            onboarding: .init(step: "registration", steps: Onboarding.stepsWithoutLink),
            registration: .init()
        ))
    }

    @Test("説明画面からApple IDでログインすると、登録済みのアカウントでホームに入る")
    func signInWithAppleFromWelcome() async throws {
        // Arrange

        let driver = try await settledDriver(.launchSignedOut)
        try driver.perform("openLogin")

        // Act

        try await driver.performAndSettle("signInWithApple", ["result": "success"])

        // Assert

        #expect(driver.snapshot == AppSnapshot(
            currentScreen: .launchHome,
            availableActions: [],
            appLaunch: .init(screen: "home", accountId: "own", isAnonymous: false, cohabitantId: "fixture-cohabitant")
        ))
    }

    @Test("アカウントを取得できずにサインアウトしたあと、Apple IDでログインし直すとホームに入る")
    func signInAgainAfterAccountLoadFails() async throws {
        // Arrange

        let driver = try await settledDriver(.launchAccountLoadFails)
        try driver.perform("dismissError")
        try driver.perform("openLogin")

        // Act

        try await driver.performAndSettle("signInWithApple", ["result": "success"])

        // Assert

        #expect(driver.snapshot == AppSnapshot(
            currentScreen: .launchHome,
            availableActions: [],
            appLaunch: .init(screen: "home", accountId: "own", isAnonymous: false, cohabitantId: "fixture-cohabitant")
        ))
    }

    @Test("オンボーディングの全ステップを終えると、登録したアカウントでホームに入る")
    func finishOnboarding() async throws {
        // Arrange

        let driver = try await settledDriver(.launchNotRegistered)
        try await driver.performAndSettle("register", ["name": "たろう"])
        try await driver.performAndSettle("later")
        try await driver.performAndSettle("skipNotification")

        // Act

        try await driver.performAndSettle("skipPremium")

        // Assert

        #expect(driver.snapshot == AppSnapshot(
            currentScreen: .launchHome,
            availableActions: [],
            appLaunch: .init(screen: "home", accountId: "anonymous", isAnonymous: true)
        ))
    }

    @Test("オンボーディングで隣にいるパートナーとグループを作り、Apple連携して終えると、グループに入ったアカウントでホームに入る")
    func finishOnboardingAfterRegisteringCohabitant() async throws {
        // Arrange

        let driver = try await settledDriver(.launchNotRegistered)
        try await driver.performAndSettle("register", ["name": "たろう"])
        try await driver.performAndSettle("nearby")
        try await driver.performAndSettle("closeCohabitantRegistration", ["result": "registered"])
        try await driver.performAndSettle("signInWithApple", ["result": "success"])
        try await driver.performAndSettle("skipNotification")

        // Act

        try await driver.performAndSettle("skipPremium")

        // Assert

        #expect(driver.snapshot == AppSnapshot(
            currentScreen: .launchHome,
            availableActions: [],
            appLaunch: .init(
                screen: "home",
                accountId: "anonymous",
                isAnonymous: false,
                cohabitantId: AppIntrospector.joinedCohabitantId
            )
        ))
    }

}

private extension AppLaunchBehaviorTests {

    /// 起動して、最初の認証の反映を終えるまで待ったドライバー
    func settledDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
        let driver = try await BehaviorDriver(scenario)
        await driver.introspector.settle()
        return driver
    }

    func welcomeScreen(
        actions: [ActionDescriptor] = AuthExpectations.welcomeActions,
        auth: AuthSnapshot = .init(),
        welcome: WelcomeSnapshot = .init()
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: .welcome,
            availableActions: actions,
            auth: auth,
            welcome: welcome,
            appLaunch: .init(screen: "welcome")
        )
    }

    /// 匿名で始めたオンボーディングの画面
    func onboardingScreen(
        _ currentScreen: ScreenName,
        actions: [ActionDescriptor],
        onboarding: OnboardingSnapshot,
        registration: OnboardingRegistrationSnapshot
    ) -> AppSnapshot {
        var expected = Onboarding.screen(
            currentScreen,
            actions: actions,
            onboarding: onboarding,
            registration: registration
        )
        expected.appLaunch = .init(screen: "onboarding", accountId: "anonymous", isAnonymous: true)
        return expected
    }

}
