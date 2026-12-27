//
//  PushedScreenBackBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// pushで開いた画面がアラート・確認・複数選択モードの間は、戻る操作を並べない（iOSでは戻るボタンを押せない）
@MainActor
struct PushedScreenBackBehaviorTests {

    private let dashboardThanksStack = [
        ScreenLayer(screen: .dashboard, presentation: .root),
        ScreenLayer(screen: .thanksTargetList, presentation: .push),
    ]

    private let cookingRow = ThanksTargetListSnapshot.Item(
        id: "cooking",
        title: "料理",
        date: "2026-01-01",
        executorIds: ["partner"]
    )

    @Test("pushした今日の未完了の家事の一覧で、まわす確認のアラートを出している間は、戻る操作を並べない")
    func incompleteListPostponeConfirmationHidesBack() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboardManyIncomplete)
        await driver.introspector.settle()
        try await driver.performAndSettle("showMoreIncomplete")

        // Act

        try await driver.performAndSettle("menu", ["id": "laundry", "action": "postponeToTomorrow"])

        // Assert

        var expected = AppSnapshot(
            currentScreen: .incompleteHouseworkList,
            availableActions: [
                ActionDescriptor(name: "confirmPostpone", summary: "確認のアラートで「まわす」「まとめる」を押す"),
                ActionDescriptor(name: "cancelPostpone", summary: "確認のアラートで「キャンセル」を押す"),
            ],
            incompleteHouseworkList: .init(
                items: [
                    boardItem("cleaning", title: "掃除", point: 20, menuActions: todayIncompleteMenu),
                    boardItem("bath", title: "風呂掃除", point: 15, menuActions: todayIncompleteMenu),
                    boardItem("laundry", title: "洗濯", point: 10, menuActions: todayIncompleteMenu),
                    boardItem("dishes", title: "皿洗い", point: 5, menuActions: todayIncompleteMenu),
                    boardItem("trash", title: "ゴミ出し", point: 5, menuActions: todayIncompleteMenu),
                ],
                postponeConfirmation: .init(destination: "2026-01-02", reason: "sameTitle")
            )
        )
        expected.screenStack = [
            ScreenLayer(screen: .dashboard, presentation: .root),
            ScreenLayer(screen: .incompleteHouseworkList, presentation: .push),
        ]
        #expect(driver.snapshot == expected)
    }

    @Test("pushしたありがとうの一覧で、送信のエラーのアラートを出している間は、戻る操作を並べない")
    func thanksTargetListErrorHidesBack() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboardWriteFailsOnce)
        await driver.introspector.settle()
        try await driver.performAndSettle("openThanksPrompt")

        // Act

        try await driver.performAndSettle("sendThanks", ["id": "cooking"])

        // Assert

        var expected = AppSnapshot(
            currentScreen: .thanksTargetList,
            availableActions: [ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる")],
            thanksTargetList: .init(items: [cookingRow], notSentCount: 1, error: "noNetwork")
        )
        expected.screenStack = dashboardThanksStack
        #expect(driver.snapshot == expected)
    }

    @Test("pushしたありがとうの一覧で、複数選択モードの間は、戻る操作を並べない（iOSは戻るボタンを隠す）")
    func thanksTargetListSelectingHidesBack() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()
        try await driver.performAndSettle("openThanksPrompt")

        // Act

        try await driver.performAndSettle("startSelecting")

        // Assert

        var expected = AppSnapshot(
            currentScreen: .thanksTargetList,
            availableActions: [
                ActionDescriptor(
                    name: "select",
                    summary: "家事を選ぶ（まだありがとうを送っていない家事だけ選べる）",
                    arguments: ["id"]
                ),
                ActionDescriptor(name: "stopSelecting", summary: "選択をやめるボタンを押す"),
            ],
            thanksTargetList: .init(items: [cookingRow], notSentCount: 1, isSelecting: true)
        )
        expected.screenStack = dashboardThanksStack
        #expect(driver.snapshot == expected)
    }

    @Test("家事ボードから開いた家事詳細で、まわす確認のアラートを出している間は、戻る操作を並べない")
    func pushedDetailPostponeConfirmationHidesBack() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoardPostponeSameTitle)
        try await driver.performAndSettle("openDetail", ["id": "laundry"])
        try driver.perform("postpone")

        // Act

        try await driver.performAndSettle("selectPostponeDate", ["date": "2026-01-02"])

        // Assert

        let laundry = HouseworkDetailItemSnapshot(id: "laundry", title: "洗濯", point: 10, state: "incomplete")
        var expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: [
                ActionDescriptor(name: "confirmPostpone", summary: "確認のアラートで「まわす」「まとめる」を押す"),
                ActionDescriptor(name: "cancelPostpone", summary: "確認のアラートで「キャンセル」を押す"),
            ],
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: HouseworkDetailImageSnapshot(addState: "premiumRequired"),
                primaryAction: "complete",
                menuActions: ["request", "postpone", "remove"],
                postponeConfirmation: .init(destination: "2026-01-02", reason: "sameTitle")
            )
        )
        expected.screenStack = [
            ScreenLayer(screen: .houseworkBoard, presentation: .root),
            ScreenLayer(screen: .houseworkDetail, presentation: .push),
        ]
        #expect(driver.snapshot == expected)
    }

}
