//
//  P2PRegistrationFailureBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 近くの相手とP2Pで登録する画面で、相手が取り消す・切れる・送れない・参加できないとき
@MainActor
@Suite(.supported(by: .p2pRegistration))
struct P2PRegistrationFailureBehaviorTests {

    private typealias Expected = CohabitantRegistrationExpectations

    @Test("登録を開始しても相手が確認でキャンセルすると、相手がキャンセルしたアラートを出す")
    func partnerCancels() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistrationPartnerCancels)

        // Act

        try await driver.performAndSettle("startRegistration")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantRegistration,
            availableActions: [Expected.closeAlert],
            cohabitantRegistrationHost: .init(),
            cohabitantRegistration: .init(connectedPeers: [Expected.hanako], isConfirmed: true, alert: "rejectedByPeer")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("相手がキャンセルしたアラートを閉じると、もう一度「登録を開始する」を押せる")
    func partnerCancels_closeAlert() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistrationPartnerCancels)
        try await driver.performAndSettle("startRegistration")

        // Act

        try await driver.performAndSettle("closeAlert")

        // Assert

        #expect(driver.snapshot == Expected.found(Expected.hanako))
    }

    @Test("登録を開始したときに相手との接続が切れると、相手を探し直す（招待リンクの導線に戻る）")
    func partnerLeaves() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistrationPartnerLeaves)

        // Act

        try await driver.performAndSettle("startRegistration")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantRegistration,
            availableActions: [Expected.invite, Expected.tick, Expected.close],
            cohabitantRegistrationHost: .init(),
            cohabitantRegistration: .init()
        )
        #expect(driver.snapshot == expected)
    }

    @Test("相手へ送れなかったら、接続エラーのアラートを出し、切れた接続から探し直す")
    func sendFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistrationSendFails)

        // Act

        try await driver.performAndSettle("startRegistration")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantRegistration,
            availableActions: [Expected.closeAlert],
            cohabitantRegistrationHost: .init(),
            cohabitantRegistration: .init(alert: "sendFailed")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("相手の招待でグループに参加できないと、登録に失敗したアラートを出す")
    func joinFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistrationJoinFails)
        try await driver.performAndSettle("startRegistration")

        // Act

        try await driver.performAndSettle("tick")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantRegistration,
            availableActions: [Expected.closeAlert],
            cohabitantRegistrationHost: .init(partnerPhase: "processing"),
            cohabitantRegistration: .init(
                phase: "processing",
                role: "follower",
                connectedPeers: [Expected.aiko],
                alert: "registrationFailed"
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("登録に失敗したアラートを閉じると、画面を閉じる")
    func joinFails_closeAlert() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistrationJoinFails)
        try await driver.performAndSettle("startRegistration")
        try await driver.performAndSettle("tick")

        // Act

        try await driver.performAndSettle("closeAlert")

        // Assert

        #expect(driver.snapshot == Expected.host(partnerPhase: "processing"))
    }

    @Test("相手が見つかる前に「リンクで招待」を押すと、招待を発行して共有シートを出す")
    func invite() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistrationPartnerLeaves)
        try await driver.performAndSettle("startRegistration")

        // Act

        try await driver.performAndSettle("invite")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantRegistrationShareSheet,
            availableActions: [Expected.finishShare],
            cohabitantRegistrationHost: .init(),
            cohabitantRegistration: .init(sharingInvitationToken: "own-invitation")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("招待リンクを共有し終えると、画面を閉じる")
    func finishShare() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settledRegistration(.p2pRegistrationPartnerLeaves)
        try await driver.performAndSettle("startRegistration")
        try await driver.performAndSettle("invite")

        // Act

        try await driver.performAndSettle("finishShare", ["completed": "true"])

        // Assert

        #expect(driver.snapshot == Expected.host())
    }

}
