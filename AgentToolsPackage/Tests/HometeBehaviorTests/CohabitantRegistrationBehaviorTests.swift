//
//  CohabitantRegistrationBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 近くの相手とP2Pで登録する画面。開く元の画面は代役（`FixtureCohabitantRegistrationHost`）が受け持ち、
/// 相手の端末はfixture（`FixtureP2PBackend`）が状態機械をもう1つ動かして演じる。fixtureでしか動かせない（`Scenario.requiresFixture`）
@MainActor
@Suite(.supported(by: .p2pRegistration))
struct CohabitantRegistrationBehaviorTests {

    private typealias Expected = CohabitantRegistrationExpectations

    @Test("開くとアカウントを確かめてセッションを張り、探し始めると近くの相手が見つかってつながる")
    func start() async throws {
        // Act

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistration)

        // Assert

        #expect(driver.snapshot == Expected.found(Expected.hanako))
    }

    @Test("「登録を開始する」を押すと相手も開始し、名前が先に並ぶ自分がリーダーとして登録処理に入る")
    func startRegistration() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistration)

        // Act

        try await driver.performAndSettle("startRegistration")

        // Assert

        #expect(driver.snapshot == Expected.processing(Expected.hanako, role: "lead"))
    }

    @Test("役割を送り合うと、リーダーの自分が招待を配り、相手の参加を受けて自分のアカウントにグループのIDが入る")
    func tick_lead() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistration)
        try await driver.performAndSettle("startRegistration")

        // Act

        try await driver.performAndSettle("tick")

        // Assert

        #expect(driver.snapshot == Expected.completed(Expected.hanako))
    }

    @Test("相手がリーダーのときは、相手の招待で自分がグループに参加する")
    func tick_follower() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistrationFollower)
        try await driver.performAndSettle("startRegistration")

        // Act

        try await driver.performAndSettle("tick")

        // Assert

        #expect(driver.snapshot == Expected.completed(Expected.aiko))
    }

    @Test("登録完了の画面のボタンを押すと、画面を閉じる")
    func finish() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistration)
        try await driver.performAndSettle("startRegistration")
        try await driver.performAndSettle("tick")

        // Act

        try await driver.performAndSettle("finish")

        // Assert

        #expect(driver.snapshot == Expected.host(cohabitantId: "p2p-cohabitant", partnerPhase: "completed"))
    }

    @Test("閉じるボタンを押すと、終了するかを確かめる")
    func close() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistration)

        // Act

        try await driver.performAndSettle("close")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantRegistration,
            availableActions: [Expected.confirmClose, Expected.continueRegistration],
            cohabitantRegistrationHost: .init(),
            cohabitantRegistration: .init(connectedPeers: [Expected.hanako], isPresentingCancelConfirm: true)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("終了の確認で「終了する」を押すと、相手との接続を切って画面を閉じる")
    func confirmClose() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistration)
        try await driver.performAndSettle("close")

        // Act

        try await driver.performAndSettle("confirmClose")

        // Assert

        #expect(driver.snapshot == Expected.host())
    }

    @Test("登録処理の途中で閉じてから開き直し、もう一度「登録を開始する」を押すと、相手も選び直して登録処理に入る")
    func restartRegistration() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistration)
        try await driver.performAndSettle("startRegistration")
        try await driver.performAndSettle("close")
        try await driver.performAndSettle("confirmClose")
        try await driver.performAndSettle("openRegistration")

        // Act

        try await driver.performAndSettle("startRegistration")

        // Assert

        #expect(driver.snapshot == Expected.processing(Expected.hanako, role: "lead"))
    }

}
