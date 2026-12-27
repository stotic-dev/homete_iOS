//
//  DashboardQuickActionBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// ダッシュボードの今日の家事・やり残している家事の行のメニュー（クイックアクション）
@MainActor
struct DashboardQuickActionBehaviorTests {

    private typealias Expected = DashboardExpectations

    @Test("やり残している家事の行のメニューで「今日にまわす」を選ぶと、今日の家事に移し、やり残しから外す")
    func postponePastToToday() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()

        // Act

        try await driver.performAndSettle("menu", ["id": "trash", "action": "postponeToToday"])

        // Assert

        var expected = Expected.dashboard(
            availableActions: Expected.dashboardActions(isPremium: false, hasPastIncomplete: false),
            pastIncompleteHousework: .init(sections: []),
            rowMenuActions: [
                "laundry": ["complete", "postponeToTomorrow", "remove"],
                "trash": ["complete", "postponeToTomorrow", "remove"],
            ]
        )
        expected.todayHousework = .init(
            incomplete: [Expected.laundry, Expected.trash],
            completedCount: 1,
            totalCount: 3
        )
        #expect(driver.snapshot == expected)
    }

    @Test("今日の家事の行のメニューで「完了にする」を選ぶと、その家事を完了にするシートを出す")
    func menuCompleteOnToday() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()

        // Act

        try driver.perform("menu", ["id": "laundry", "action": "complete"])

        // Assert

        var expected = Expected.dashboard(availableActions: completionActions())
        expected.currentScreen = .houseworkComplete
        expected.houseworkComplete = .init(
            houseworkId: "laundry",
            title: "洗濯",
            effort: "normal",
            selectableMemberIds: ["own", "partner"],
            executors: [.init(userId: "own", percentage: 100)],
            totalPoint: 10
        )
        #expect(driver.snapshot == expected)
    }

    @Test(
        "行のメニューで書き込みに失敗すると、エラーのアラートを出し、閉じるまでほかの操作はできない",
        .supported(by: .dashboardWriteFailsOnce)
    )
    func menuWriteFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboardWriteFailsOnce)
        await driver.introspector.settle()

        // Act

        try await driver.performAndSettle("menu", ["id": "laundry", "action": "remove"])

        // Assert

        let expected = Expected.dashboard(
            availableActions: [ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる")],
            dashboard: .init(
                showsAdvertisement: true,
                showsTemplateBanner: true,
                rowMenuActions: Expected.rowMenuActionsAtStart,
                quickActionError: "noNetwork"
            )
        )
        #expect(driver.snapshot == expected)
    }

}
