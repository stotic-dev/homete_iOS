//
//  EncouragementBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// ダッシュボードの励ましのカード
@MainActor
@Suite(.supported(by: .dashboardThanksReceived))
struct EncouragementBehaviorTests {

    @Test("ありがとうを伝え終えていれば、ねぎらいのコメントと、届いたありがとうを出す")
    func start() async throws {
        // Act

        let driver = try await BehaviorDriver(.dashboardThanksReceived)
        await driver.introspector.settle()

        // Assert

        let expected = thanksReceivedDashboard(
            availableActions: [dismissReceivedThanksAction] + otherActions,
            receivedThanks: .init(count: 1, senderNames: ["はなこ"])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("届いたありがとうの×を押すと、届いたありがとうを隠し、×の操作も無くなる")
    func dismissReceivedThanks() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboardThanksReceived)
        await driver.introspector.settle()

        // Act

        try await driver.performAndSettle("dismissReceivedThanks")

        // Assert

        let expected = thanksReceivedDashboard(availableActions: otherActions, receivedThanks: nil)
        #expect(driver.snapshot == expected)
    }

}

private extension EncouragementBehaviorTests {

    var dismissReceivedThanksAction: ActionDescriptor {
        ActionDescriptor(name: "dismissReceivedThanks", summary: "届いたありがとうの×を押す（その日は出さない）")
    }

    /// 励ましのカードのほかの操作。今日の家事は2件とも完了済みで、やり残しも無い
    var otherActions: [ActionDescriptor] {
        DashboardExpectations.dashboardActions(
            isPremium: false,
            hasTodayIncomplete: false,
            hasPastIncomplete: false,
            leadsThanksPrompt: false
        )
    }

    /// 今日の家事が2件とも完了済みのダッシュボード
    func thanksReceivedDashboard(
        availableActions: [ActionDescriptor],
        receivedThanks: EncouragementSnapshot.ReceivedThanks?
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: .dashboard,
            availableActions: availableActions,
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
            )
        )
    }

}
