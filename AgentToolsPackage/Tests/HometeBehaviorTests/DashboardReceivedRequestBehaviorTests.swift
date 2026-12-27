//
//  DashboardReceivedRequestBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// ダッシュボードの励ましのカードの先頭に出す「あなたへのお願い」（ADR-0087）
@MainActor
struct DashboardReceivedRequestBehaviorTests {

    @Test("今日の未完了の家事を同居人からお願いされていると、励ましのカードの先頭にあなたへのお願いを出す")
    func showsReceivedRequest() async throws {
        // Arrange & Act

        let driver = try await BehaviorDriver(.dashboardRequested)

        // Assert

        let expected = EncouragementSnapshot(lead: "receivedRequest", promptCount: 1)
        #expect(driver.snapshot.encouragement == expected)
    }

    @Test("お願いされた家事を完了にすると、あなたへのお願いを出さなくなる")
    func hidesReceivedRequestAfterCompletion() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboardRequested)
        try driver.perform("complete", ["id": "cleaning"])

        // Act

        try await driver.performAndSettle("save")
        try await driver.performAndSettle("finishPraise")

        // Assert

        // パートナーが完了にした料理にまだありがとうを伝えていないので、ありがとうの促しに替わる
        let expected = EncouragementSnapshot(lead: "thanksPrompt", promptCount: 1)
        #expect(driver.snapshot.encouragement == expected)
    }

}
