//
//  DashboardNavigationBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// ダッシュボードからpushで開く画面を、同じセッションのままたどる（doc/adr/0086）
@MainActor
struct DashboardNavigationBehaviorTests {

    private typealias Expected = DashboardExpectations

    @Test("ありがとうの促しを押すと、ダッシュボードの上にありがとうを伝えられる今日の家事の一覧を重ね、戻る操作を並べる")
    func openThanksPromptPushesThanksTargetList() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()

        // Act

        try await driver.performAndSettle("openThanksPrompt")

        // Assert

        var expected = AppSnapshot(
            currentScreen: .thanksTargetList,
            availableActions: [
                ActionDescriptor(
                    name: "sendThanks",
                    summary: "ハートを押す（ありがとうだけを伝える。まだ送っていない家事だけ）",
                    arguments: ["id"]
                ),
                ActionDescriptor(name: "openThanks", summary: "家事の行を押す（メッセージを添えるシートを出す）", arguments: ["id"]),
                ActionDescriptor(name: "startSelecting", summary: "「選択」を押す（複数選択モードに入る）"),
                ActionDescriptor(name: "back", summary: "戻るボタンを押す（pushした画面を閉じる）"),
            ],
            thanksTargetList: ThanksTargetListSnapshot(
                items: [.init(id: "cooking", title: "料理", date: "2026-01-01", executorIds: ["partner"])],
                notSentCount: 1
            )
        )
        expected.screenStack = [
            ScreenLayer(screen: .dashboard, presentation: .root),
            ScreenLayer(screen: .thanksTargetList, presentation: .push),
        ]
        #expect(driver.snapshot == expected)
    }

    @Test("pushした一覧で戻るボタンを押すと、ダッシュボードに戻り、画面の並びを出さなくなる")
    func backFromThanksTargetListReturnsToDashboard() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()
        try await driver.performAndSettle("openThanksPrompt")

        // Act

        try await driver.performAndSettle("back")

        // Assert

        let expected = Expected.dashboard(availableActions: Expected.dashboardActions(isPremium: false))
        #expect(driver.snapshot == expected)
    }

}
