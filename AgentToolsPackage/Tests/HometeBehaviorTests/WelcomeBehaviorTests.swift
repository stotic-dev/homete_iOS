//
//  WelcomeBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// ログイン前の説明画面と、そこからシートで出すApple IDでのログイン
///
/// シナリオは認証状態の終わらないリスナーを始めるので、テストの後に片付ける（`.tearsDownScenarios`）。
/// サインインに成功しても、iOSのようにRootViewが画面を差し替えることはしない。`auth`が変わったことで確かめる
@MainActor
@Suite(.supported(by: .welcome), .tearsDownScenarios)
struct WelcomeBehaviorTests {

    private typealias Expect = AuthExpectations

    @Test("説明画面を開くと、サインインしていない状態で「はじめる」とログインを並べる")
    func open() async throws {
        // Act

        let driver = try await settledDriver(.welcome)

        // Assert

        #expect(driver.snapshot == welcomeScreen())
    }

    @Test("招待リンクを開いてから起動すると、招待した人の名前を案内する")
    func openInvited() async throws {
        // Act

        let driver = try await settledDriver(.welcomeInvited)

        // Assert

        #expect(driver.snapshot == welcomeScreen(welcome: .init(isInvited: true, inviterName: "はなこ")))
    }

    @Test("「はじめる」を押すと、匿名でサインインし、画面が差し替わるまで通信中の表示のままにする")
    func start() async throws {
        // Arrange

        let driver = try await settledDriver(.welcome)

        // Act

        try await driver.performAndSettle("start")

        // Assert

        let expected = welcomeScreen(actions: [], auth: Expect.anonymousAuth, welcome: .init(isLoading: true))
        #expect(driver.snapshot == expected)
    }

    @Test("匿名でのサインインに失敗すると、エラーを出す")
    func startFails() async throws {
        // Arrange

        let driver = try await settledDriver(.welcomeFails)

        // Act

        try await driver.performAndSettle("start")

        // Assert

        #expect(driver.snapshot == welcomeScreen(actions: [Expect.dismissError], welcome: .init(error: "noNetwork")))
    }

    @Test("エラーを閉じると、説明画面に戻る")
    func dismissError() async throws {
        // Arrange

        let driver = try await settledDriver(.welcomeFails)
        try await driver.performAndSettle("start")

        // Act

        try await driver.performAndSettle("dismissError")

        // Assert

        #expect(driver.snapshot == welcomeScreen())
    }

    @Test("「すでにアカウントをお持ちの方」を押すと、Apple IDでのログインをシートで出す")
    func openLogin() async throws {
        // Arrange

        let driver = try await settledDriver(.welcome)

        // Act

        try await driver.performAndSettle("openLogin")

        // Assert

        #expect(driver.snapshot == loginScreen())
    }

    @Test("Appleでサインインすると、ログインし、画面が差し替わるまで通信中の表示のままにする")
    func signInWithApple() async throws {
        // Arrange

        let driver = try await loginDriver(.welcome)

        // Act

        try await driver.performAndSettle("signInWithApple", ["result": "success"])

        // Assert

        let expected = loginScreen(actions: [], auth: .init(accountId: "own"), login: .init(isLoading: true))
        #expect(driver.snapshot == expected)
    }

    @Test("Appleのシートを自分で閉じると、エラーを出さずにログインのシートに留まる")
    func signInWithAppleCanceled() async throws {
        // Arrange

        let driver = try await loginDriver(.welcome)

        // Act

        try await driver.performAndSettle("signInWithApple", ["result": "canceled"])

        // Assert

        #expect(driver.snapshot == loginScreen())
    }

    @Test("Appleのシートで失敗すると、認証のエラーを出す")
    func signInWithAppleFailed() async throws {
        // Arrange

        let driver = try await loginDriver(.welcome)

        // Act

        try await driver.performAndSettle("signInWithApple", ["result": "failed"])

        // Assert

        #expect(driver.snapshot == loginScreen(actions: [Expect.dismissError], login: .init(error: "failAuth")))
    }

    @Test("ログインに失敗すると、ログインのシートにエラーを出す")
    func loginFails() async throws {
        // Arrange

        let driver = try await loginDriver(.welcomeFails)

        // Act

        try await driver.performAndSettle("signInWithApple", ["result": "success"])

        // Assert

        #expect(driver.snapshot == loginScreen(actions: [Expect.dismissError], login: .init(error: "noNetwork")))
    }

    @Test("ログインのシートを下へスワイプすると、説明画面に戻る")
    func dismissLogin() async throws {
        // Arrange

        let driver = try await loginDriver(.welcome)

        // Act

        try await driver.performAndSettle("dismiss")

        // Assert

        #expect(driver.snapshot == welcomeScreen())
    }

}

private extension WelcomeBehaviorTests {

    /// 招待の読み込みが終わった説明画面
    func settledDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
        let driver = try await BehaviorDriver(scenario)
        await driver.introspector.settle()
        return driver
    }

    /// ログインのシートを出した説明画面
    func loginDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
        let driver = try await settledDriver(scenario)
        try await driver.performAndSettle("openLogin")
        return driver
    }

    func welcomeScreen(
        actions: [ActionDescriptor] = AuthExpectations.welcomeActions,
        auth: AuthSnapshot = .init(),
        welcome: WelcomeSnapshot = .init()
    ) -> AppSnapshot {
        AppSnapshot(currentScreen: .welcome, availableActions: actions, auth: auth, welcome: welcome)
    }

    func loginScreen(
        actions: [ActionDescriptor] = AuthExpectations.loginActions,
        auth: AuthSnapshot = .init(),
        login: LoginSnapshot = .init()
    ) -> AppSnapshot {
        AppSnapshot(currentScreen: .login, availableActions: actions, auth: auth, welcome: .init(), login: login)
    }

}
