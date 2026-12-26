//
//  OnboardingBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// アカウント登録直後のオンボーディング（ニックネームの登録・パートナー登録・Apple連携・通知の案内・特典の説明）
///
/// シナリオは認証状態の終わらないリスナーを始めるので、テストの後に片付ける（`.tearsDownScenarios`）
@MainActor
@Suite(.supported(by: .onboarding), .tearsDownScenarios)
struct OnboardingBehaviorTests {

    private typealias Expect = OnboardingExpectations

    // MARK: 始める・ニックネームの登録

    @Test("匿名で始めると、ニックネームの登録から案内する。まだApple連携のステップは並べない")
    func open() async throws {
        // Act

        let driver = try await settledDriver(.onboarding)

        // Assert

        let expected = Expect.screen(
            .onboardingRegistration,
            actions: [Expect.register],
            onboarding: .init(step: "registration", steps: Expect.stepsWithoutLink),
            registration: .init()
        )
        #expect(driver.snapshot == expected)
    }

    @Test("Apple IDでログインして始め、通知の権限が決定済みなら、連携と通知の案内のステップを並べない")
    func openApple() async throws {
        // Act

        let driver = try await settledDriver(.onboardingApple)

        // Assert

        let expected = Expect.screen(
            .onboardingRegistration,
            actions: [Expect.register],
            onboarding: .init(
                step: "registration",
                steps: ["registration", "partnerRegistration", "premiumIntroduction"]
            ),
            auth: .init(accountId: "own", isAnonymous: false),
            registration: .init()
        )
        #expect(driver.snapshot == expected)
    }

    @Test("ニックネームを登録すると、パートナー登録へ進む")
    func register() async throws {
        // Arrange

        let driver = try await settledDriver(.onboarding)

        // Act

        try await driver.performAndSettle("register", ["name": "たろう"])

        // Assert

        #expect(driver.snapshot == partnerScreen())
    }

    @Test("登録できないニックネームは、iOSのボタンが押せないので受け付けない")
    func registerEmptyName() async throws {
        // Arrange

        let driver = try await settledDriver(.onboarding)

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("register", ["name": ""])
        }

        // Assert

        let expected = IntrospectionError(code: .invalidArguments, message: "name  は登録できません")
        #expect(error == expected)
    }

    // MARK: リンクで招待

    @Test("「招待リンクを送る」を押すと、招待を発行して共有シートを出す")
    func invite() async throws {
        // Arrange

        let driver = try await registeredDriver(.onboarding)

        // Act

        try await driver.performAndSettle("invite")

        // Assert

        let expected = partnerScreen(
            .onboardingShareSheet,
            actions: [Expect.finishShare],
            partnerRegistration: .init(sharingInvitationToken: "fixture-issued-token")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("共有を完了して共有シートを閉じると、送ったことを伝えて「次へ」を出す")
    func finishShareCompleted() async throws {
        // Arrange

        let driver = try await registeredDriver(.onboarding)
        try await driver.performAndSettle("invite")

        // Act

        try await driver.performAndSettle("finishShare", ["result": "completed"])

        // Assert

        let expected = partnerScreen(
            actions: [Expect.invite, Expect.nextAfterShare] + Expect.otherChoices,
            partnerRegistration: .init(shareState: "shared")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("共有を完了したと分からないまま閉じると、送れたかを尋ねる")
    func finishShareCanceled() async throws {
        // Arrange

        let driver = try await registeredDriver(.onboarding)
        try await driver.performAndSettle("invite")

        // Act

        try await driver.performAndSettle("finishShare", ["result": "canceled"])

        // Assert

        let expected = partnerScreen(
            actions: [Expect.invite, Expect.sentInvitation] + Expect.otherChoices,
            partnerRegistration: .init(shareState: "unconfirmed")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("匿名のまま招待を送って「次へ」を押すと、閉じられないApple連携のステップへ進む")
    func nextAfterShare() async throws {
        // Arrange

        let driver = try await registeredDriver(.onboarding)
        try await driver.performAndSettle("invite")
        try await driver.performAndSettle("finishShare", ["result": "completed"])

        // Act

        try await driver.performAndSettle("nextAfterShare")

        // Assert

        #expect(driver.snapshot == accountLinkScreen())
    }

    @Test("招待の発行に失敗すると、エラーを出す")
    func inviteFails() async throws {
        // Arrange

        let driver = try await registeredDriver(.onboardingFails)

        // Act

        try await driver.performAndSettle("invite")

        // Assert

        let expected = partnerScreen(
            actions: [AuthExpectations.dismissError],
            partnerRegistration: .init(error: "noNetwork")
        )
        #expect(driver.snapshot == expected)
    }

    // MARK: Apple連携

    @Test("Apple連携のステップで連携すると、匿名でなくなり通知の案内へ進む")
    func link() async throws {
        // Arrange

        let driver = try await registeredDriver(.onboarding)
        try await driver.performAndSettle("invite")
        try await driver.performAndSettle("finishShare", ["result": "completed"])
        try await driver.performAndSettle("nextAfterShare")

        // Act

        try await driver.performAndSettle("signInWithApple", ["result": "success"])

        // Assert

        let expected = Expect.screen(
            .onboardingNotificationPermission,
            actions: Expect.notificationActions,
            onboarding: .init(
                step: "notificationPermission",
                steps: Expect.stepsWithLink,
                registeredAccountId: "anonymous"
            ),
            auth: .init(accountId: "anonymous", isAnonymous: false),
            notification: .init()
        )
        #expect(driver.snapshot == expected)
    }

    // MARK: 招待された・近くの相手と登録・あとで

    @Test("「招待リンクを受け取った」を押してクリップボードに招待リンクがあると、参加確認を出す")
    func invited() async throws {
        // Arrange

        let driver = try await registeredDriver(.onboarding)

        // Act

        try await driver.performAndSettle("invited")

        // Assert

        let expected = partnerScreen(
            .onboardingCohabitantJoin,
            actions: [Expect.closeCohabitantJoin],
            partnerRegistration: .init(pendingInvitationToken: "fixture-pasted-token")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("クリップボードに招待リンクが無いと、見つからなかったことを出す")
    func invitedNotFound() async throws {
        // Arrange

        let driver = try await registeredDriver(.onboardingFails)

        // Act

        try await driver.performAndSettle("invited")

        // Assert

        #expect(driver.snapshot == partnerScreen(partnerRegistration: .init(isInvitationNotFound: true)))
    }

    @Test("招待に参加して参加確認を閉じると、匿名なのでApple連携のステップへ進む")
    func joinCohabitant() async throws {
        // Arrange

        let driver = try await registeredDriver(.onboarding)
        try await driver.performAndSettle("invited")

        // Act

        try await driver.performAndSettle("closeCohabitantJoin", ["result": "joined"])

        // Assert

        #expect(driver.snapshot == accountLinkScreen())
    }

    @Test("参加を断って参加確認を閉じると、選択肢に戻る")
    func declineCohabitantJoin() async throws {
        // Arrange

        let driver = try await registeredDriver(.onboarding)
        try await driver.performAndSettle("invited")

        // Act

        try await driver.performAndSettle("closeCohabitantJoin", ["result": "declined"])

        // Assert

        #expect(driver.snapshot == partnerScreen())
    }

    @Test("登録しないままP2Pでの登録画面を閉じると、選択肢に戻る")
    func cancelCohabitantRegistration() async throws {
        // Arrange

        let driver = try await registeredDriver(.onboarding)
        try await driver.performAndSettle("nearby")

        // Act

        try await driver.performAndSettle("closeCohabitantRegistration", ["result": "canceled"])

        // Assert

        #expect(driver.snapshot == partnerScreen())
    }

    @Test("匿名でも「あとで登録する」を押すと、Apple連携を求めずに通知の案内へ進む")
    func later() async throws {
        // Arrange

        let driver = try await registeredDriver(.onboarding)

        // Act

        try await driver.performAndSettle("later")

        // Assert

        let expected = Expect.screen(
            .onboardingNotificationPermission,
            actions: Expect.notificationActions,
            onboarding: .init(
                step: "notificationPermission",
                steps: Expect.stepsWithoutLink,
                registeredAccountId: "anonymous"
            ),
            notification: .init()
        )
        #expect(driver.snapshot == expected)
    }

}

private extension OnboardingBehaviorTests {

    /// iOSでは表示した直後に通知の案内が要るかを確かめるので、それを終えてから始める
    func settledDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
        let driver = try await BehaviorDriver(scenario)
        await driver.introspector.settle()
        return driver
    }

    /// ニックネームを登録して、パートナー登録の画面まで進める
    func registeredDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
        let driver = try await settledDriver(scenario)
        try await driver.performAndSettle("register", ["name": "たろう"])
        return driver
    }

    /// 匿名で始めて、ニックネームを登録した後のパートナー登録の画面
    func partnerScreen(
        _ currentScreen: ScreenName = .partnerRegistration,
        actions: [ActionDescriptor] = Expect.partnerChoices,
        partnerRegistration: PartnerRegistrationSnapshot = .init()
    ) -> AppSnapshot {
        Expect.screen(
            currentScreen,
            actions: actions,
            onboarding: .init(
                step: "partnerRegistration",
                steps: Expect.stepsWithoutLink,
                registeredAccountId: "anonymous"
            ),
            partnerRegistration: partnerRegistration
        )
    }

    /// 匿名のままパートナー登録で行動した後の、閉じられないApple連携のステップ
    func accountLinkScreen() -> AppSnapshot {
        Expect.screen(
            .accountLink,
            actions: [AuthExpectations.signInWithApple],
            onboarding: .init(step: "accountLink", steps: Expect.stepsWithLink, registeredAccountId: "anonymous"),
            accountLink: .init(entry: "onboarding", isClosable: false)
        )
    }

}
