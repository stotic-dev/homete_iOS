//
//  AccountLinkBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 匿名のアカウントをAppleアカウントと連携する画面
///
/// シナリオは認証状態の終わらないリスナーを始めるので、テストの後に片付ける（`.tearsDownScenarios`）
@MainActor
@Suite(.supported(by: .accountLink), .tearsDownScenarios)
struct AccountLinkBehaviorTests {

    private typealias Expect = AuthExpectations

    @Test("設定から開くと、閉じるボタンのある連携の画面を出す")
    func open() async throws {
        // Act

        let driver = try await BehaviorDriver(.accountLink)

        // Assert

        #expect(driver.snapshot == accountLinkScreen())
    }

    @Test("全画面で連携を求められたときは、閉じるボタンを出さない")
    func openRequired() async throws {
        // Act

        let driver = try await BehaviorDriver(.accountLinkRequired)

        // Assert

        let expected = accountLinkScreen(
            actions: Expect.accountLinkActions(isClosable: false),
            accountLink: .init(entry: "required", isClosable: false)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("Appleでサインインすると、連携して匿名でなくなり、画面を閉じる")
    func link() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.accountLink)

        // Act

        try await driver.performAndSettle("signInWithApple", ["result": "success"])

        // Assert

        let expected = hostScreen(
            actions: [],
            lastFinish: .completed,
            auth: .init(accountId: "anonymous", isAnonymous: false)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("Appleのシートを自分で閉じると、エラーを出さずに連携の画面に留まる")
    func signInWithAppleCanceled() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.accountLink)

        // Act

        try await driver.performAndSettle("signInWithApple", ["result": "canceled"])

        // Assert

        #expect(driver.snapshot == accountLinkScreen())
    }

    @Test("連携に失敗すると、エラーを出す")
    func linkFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.accountLinkFails)

        // Act

        try await driver.performAndSettle("signInWithApple", ["result": "success"])

        // Assert

        let expected = accountLinkScreen(
            actions: [Expect.dismissError],
            accountLink: .init(entry: "setting", isClosable: true, error: "noNetwork")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("Appleアカウントがすでに使われていると、そのアカウントへ切り替えるかを確認する")
    func alreadyInUse() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.accountLinkInUse)

        // Act

        try await driver.performAndSettle("signInWithApple", ["result": "success"])

        // Assert

        let expected = accountLinkScreen(
            actions: Expect.existingAccountAlertActions,
            accountLink: .init(entry: "setting", isClosable: true, isPresentingExistingAccountAlert: true)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("確認で「ログインする」を押すと、既存のアカウントへ切り替えて画面を閉じる")
    func switchAccount() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.accountLinkInUse)
        try await driver.performAndSettle("signInWithApple", ["result": "success"])

        // Act

        try await driver.performAndSettle("switchAccount")

        // Assert

        let expected = hostScreen(actions: [], lastFinish: .completed, auth: .init(accountId: "existing"))
        #expect(driver.snapshot == expected)
    }

    @Test("確認で「キャンセル」を押すと、切り替えずに連携の画面に戻る")
    func cancelSwitch() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.accountLinkInUse)
        try await driver.performAndSettle("signInWithApple", ["result": "success"])

        // Act

        try await driver.performAndSettle("cancelSwitch")

        // Assert

        #expect(driver.snapshot == accountLinkScreen())
    }

    @Test("閉じるボタンを押すと、連携せずに閉じ、もう一度開ける")
    func close() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.accountLink)

        // Act

        try await driver.performAndSettle("close")

        // Assert

        #expect(driver.snapshot == hostScreen(actions: [Expect.openAccountLink], lastFinish: .closed))
    }

    @Test("Appleのシートの結果に決まった値以外を渡すと、操作を受け付けない")
    func signInWithAppleInvalidResult() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.accountLink)

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("signInWithApple", ["result": "unknown"])
        }

        // Assert

        let expected = IntrospectionError(
            code: .invalidArguments,
            message: "result unknown は渡せません（success・canceled・failed）"
        )
        #expect(error == expected)
    }

}

private extension AccountLinkBehaviorTests {

    func accountLinkScreen(
        actions: [ActionDescriptor] = AuthExpectations.accountLinkActions(isClosable: true),
        accountLink: AccountLinkSnapshot = .init(entry: "setting", isClosable: true)
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: .accountLink,
            availableActions: actions,
            auth: AuthExpectations.anonymousAuth,
            accountLinkHost: .init(),
            accountLink: accountLink
        )
    }

    func hostScreen(
        actions: [ActionDescriptor],
        lastFinish: AccountLinkFinish,
        auth: AuthSnapshot = AuthExpectations.anonymousAuth
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: .accountLinkHost,
            availableActions: actions,
            auth: auth,
            accountLinkHost: .init(lastFinish: lastFinish)
        )
    }

}
