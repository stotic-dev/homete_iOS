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
                ActionDescriptor(name: "openPastList", summary: "「昨日までの家事を見る」を押す（過去のありがとう漏れの一覧を開く）"),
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

    @Test("今日の一覧で「昨日までの家事を見る」を押すと、さらに過去の一覧を重ねる")
    func openPastListPushesPastThanksTargetList() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()
        try await driver.performAndSettle("openThanksPrompt")

        // Act

        try await driver.performAndSettle("openPastList")

        // Assert

        var expected = AppSnapshot(
            currentScreen: .pastThanksTargetList,
            availableActions: [ActionDescriptor(name: "back", summary: "戻るボタンを押す（pushした画面を閉じる）")],
            thanksTargetList: ThanksTargetListSnapshot(items: [], notSentCount: 0)
        )
        expected.screenStack = [
            ScreenLayer(screen: .dashboard, presentation: .root),
            ScreenLayer(screen: .thanksTargetList, presentation: .push),
            ScreenLayer(screen: .pastThanksTargetList, presentation: .push),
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

    @Test("今日の家事の行を押すと、ダッシュボードの上に家事詳細を重ね、詳細の戻るボタンだけを並べる")
    func openHouseworkDetailPushesDetail() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()

        // Act

        try await driver.performAndSettle("openHouseworkDetail", ["id": "laundry"])

        // Assert

        let laundry = HouseworkDetailItemSnapshot(id: "laundry", title: "洗濯", point: 10, state: "incomplete")
        var expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: [
                ActionDescriptor(name: "complete", summary: "「完了にする」を押す（完了にするシートを出す）"),
                ActionDescriptor(name: "request", summary: "「お願いする…」を押す（お願いする人を選ぶシートを出す）"),
                ActionDescriptor(name: "postpone", summary: "「別の日にまわす…」を押す（まわす日を選ぶカレンダーを出す）"),
                ActionDescriptor(name: "remove", summary: "「やらない」を押す"),
                ActionDescriptor(name: "editMemo", summary: "メモの「編集」を押す（メモの編集シートを出す）"),
                ActionDescriptor(name: "showPremium", summary: "画像の欄の追加ボタンを押す（ペイウォールを出す）"),
                ActionDescriptor(name: "back", summary: "戻るボタンを押す（家事詳細を閉じる）"),
            ],
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: HouseworkDetailImageSnapshot(addState: "premiumRequired"),
                primaryAction: "complete",
                menuActions: ["request", "postpone", "remove"]
            )
        )
        expected.screenStack = [
            ScreenLayer(screen: .dashboard, presentation: .root),
            ScreenLayer(screen: .houseworkDetail, presentation: .push),
        ]
        #expect(driver.snapshot == expected)
    }

    @Test("pushした家事詳細の戻るボタンを押すと、詳細を閉じてダッシュボードに戻る")
    func backFromHouseworkDetailReturnsToDashboard() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.dashboard)
        await driver.introspector.settle()
        try await driver.performAndSettle("openHouseworkDetail", ["id": "laundry"])

        // Act

        try await driver.performAndSettle("back")

        // Assert

        let expected = Expected.dashboard(availableActions: Expected.dashboardActions(isPremium: false))
        #expect(driver.snapshot == expected)
    }

    @Test("家事ボードで家事の行を押してから戻ると、詳細を閉じて家事ボードに戻る")
    func backFromBoardDetailReturnsToBoard() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoard)
        try await driver.performAndSettle("openDetail", ["id": "laundry"])

        // Act

        try await driver.performAndSettle("back")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(),
            houseworkBoard: freePlanBoard()
        )
        #expect(driver.snapshot == expected)
    }

    @Test("家事ボードで未登録のテンプレートの家事の行を押すと、渡した家事から詳細を作ってボードの上に重ねる")
    func openTemplateItemDetailFromBoard() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoardTemplate)

        // Act

        try await driver.performAndSettle("openDetail", ["id": "template-bath-20260101"])

        // Assert

        let bath = HouseworkDetailItemSnapshot(
            id: "template-bath-20260101",
            title: "風呂掃除",
            point: 15,
            state: "incomplete"
        )
        var expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: [
                ActionDescriptor(name: "complete", summary: "「完了にする」を押す（完了にするシートを出す）"),
                ActionDescriptor(name: "request", summary: "「お願いする…」を押す（お願いする人を選ぶシートを出す）"),
                ActionDescriptor(name: "postpone", summary: "「別の日にまわす…」を押す（まわす日を選ぶカレンダーを出す）"),
                ActionDescriptor(name: "remove", summary: "「やらない」を押す"),
                ActionDescriptor(name: "editMemo", summary: "メモの「編集」を押す（メモの編集シートを出す）"),
                ActionDescriptor(name: "showPremium", summary: "画像の欄の追加ボタンを押す（ペイウォールを出す）"),
                ActionDescriptor(name: "back", summary: "戻るボタンを押す（家事詳細を閉じる）"),
            ],
            // 未登録のテンプレートの家事は家事の一覧に無いので、代役の欄には出ない
            houseworkDetailHost: .init(housework: nil),
            houseworkDetail: .init(
                housework: bath,
                image: HouseworkDetailImageSnapshot(addState: "premiumRequired"),
                primaryAction: "complete",
                menuActions: ["request", "postpone", "remove"]
            )
        )
        expected.screenStack = [
            ScreenLayer(screen: .houseworkBoard, presentation: .root),
            ScreenLayer(screen: .houseworkDetail, presentation: .push),
        ]
        #expect(driver.snapshot == expected)
    }

    @Test("家事ボードから開いた未登録のテンプレートの家事を次週の同じ曜日へまわすと、家事テンプレートの家事にまとめる確認を出す")
    func postponeTemplateItemFromBoardDetailNeedsMerge() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoardTemplate)
        try await driver.performAndSettle("openDetail", ["id": "template-bath-20260101"])
        try driver.perform("postpone")

        // Act

        try await driver.performAndSettle("selectPostponeDate", ["date": "2026-01-08"])

        // Assert

        let bath = HouseworkDetailItemSnapshot(
            id: "template-bath-20260101",
            title: "風呂掃除",
            point: 15,
            state: "incomplete"
        )
        var expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: [
                ActionDescriptor(name: "confirmPostpone", summary: "確認のアラートで「まわす」「まとめる」を押す"),
                ActionDescriptor(name: "cancelPostpone", summary: "確認のアラートで「キャンセル」を押す"),
            ],
            houseworkDetailHost: .init(housework: nil),
            houseworkDetail: .init(
                housework: bath,
                image: HouseworkDetailImageSnapshot(addState: "premiumRequired"),
                primaryAction: "complete",
                menuActions: ["request", "postpone", "remove"],
                postponeConfirmation: .init(destination: "2026-01-08", reason: "merge")
            )
        )
        expected.screenStack = [
            ScreenLayer(screen: .houseworkBoard, presentation: .root),
            ScreenLayer(screen: .houseworkDetail, presentation: .push),
        ]
        #expect(driver.snapshot == expected)
    }

}
