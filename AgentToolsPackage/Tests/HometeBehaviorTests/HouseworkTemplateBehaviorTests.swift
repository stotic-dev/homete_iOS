//
//  HouseworkTemplateBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事テンプレートの画面のシナリオは、どれもfixtureでしか動かせない（`Scenario.requiresFixture`）
@MainActor
@Suite(.supported(by: .templateWeekly))
struct HouseworkTemplateBehaviorTests {

    @Test("テンプレートを開くと、曜日ごとの家事と毎月の家事を出し、変更が無いので元に戻す・保存はできない")
    func openTemplate() async throws {
        // Act

        let driver = try await BehaviorDriver.settled(.templateWeekly)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkTemplate,
            availableActions: templateListActions(),
            houseworkTemplate: weeklyTemplate()
        )
        #expect(driver.snapshot == expected)
    }

    @Test("パートナーも編集していると、編集しているメンバーに出す")
    func otherEditor() async throws {
        // Act

        let driver = try await BehaviorDriver.settled(.templateOtherEditor)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkTemplate,
            availableActions: templateListActions(),
            houseworkTemplate: weeklyTemplate(activeEditorIds: ["partner"])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("家事をメモ付きで追加して保存すると、未保存の変更が無くなり、バージョンが上がる")
    func addHouseworkWithMemoAndSave() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settled(.templateWeekly)
        try driver.perform("addHousework")
        try driver.perform("inputTitle", ["title": "料理"])
        try driver.perform("selectPoint", ["point": "30"])
        try driver.perform("toggleWeekday", ["day": "friday"])
        try driver.perform("openMemo")
        try driver.perform("inputText", ["text": "薄味で"])
        try await driver.performAndSettle("save")
        try driver.perform("confirm")

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let cooking = HouseworkTemplateItemSnapshot(id: "new-1", title: "料理", point: 30, memo: .init(text: "薄味で"))
        let expected = AppSnapshot(
            currentScreen: .houseworkTemplate,
            availableActions: templateListActions(),
            houseworkTemplate: weeklyTemplate(extraWeekly: [.init(day: "friday", items: [cooking])], version: 2)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("追加のモーダルでメモを開くと、メモの編集シートを出し、保存するとモーダルの入力にメモが入る")
    func memoInItemEdit() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settled(.templateWeekly)
        try driver.perform("addHousework")
        try driver.perform("openMemo")
        try driver.perform("inputText", ["text": "薄味で"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkTemplateItemEdit,
            availableActions: templateItemEditActions(),
            houseworkTemplate: weeklyTemplate(),
            houseworkTemplateItemEdit: .init(
                mode: "create",
                itemId: "new-1",
                title: "",
                point: nil,
                recurrence: .init(kind: "weekly", dayOfMonth: 1),
                canConfirm: false,
                memo: .init(text: "薄味で")
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("詳細から繰り返し方を変えて確定すると、詳細に変えた後の繰り返し方を出す")
    func editFromDetail() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settled(.templateWeekly)
        try driver.perform("openHousework", ["id": "laundry"])
        try driver.perform("edit")
        try driver.perform("toggleWeekday", ["day": "thursday"])

        // Act

        try driver.perform("confirm")

        // Assert

        let laundry = HouseworkTemplateItemSnapshot(id: "laundry", title: "洗濯", point: 10)
        let expected = AppSnapshot(
            currentScreen: .houseworkTemplateDetail,
            availableActions: templateDetailActions,
            houseworkTemplate: .init(
                content: "editing",
                weekly: [.init(day: "monday", items: [cleaning, laundry])],
                monthly: [drain],
                hasUnsavedChanges: true,
                version: 1,
                detail: .init(item: laundry, recurrence: .init(kind: "weekly", weekdays: ["monday"])),
                showsAd: true
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("パートナーの保存と競合すると、破棄の確認を出し、破棄するとパートナーの保存した内容を読み直す")
    func conflictWithPartner() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settled(.templateConflict)
        try driver.perform("deleteFromDay", ["id": "laundry", "day": "thursday"])
        try await driver.performAndSettle("save")
        #expect(driver.snapshot.availableActions == conflictActions)

        // Act

        try await driver.performAndSettle("confirmDiscard")

        // Assert

        let cooking = HouseworkTemplateItemSnapshot(id: "cooking", title: "料理", point: 30)
        let expected = AppSnapshot(
            currentScreen: .houseworkTemplate,
            availableActions: templateListActions(),
            houseworkTemplate: weeklyTemplate(extraWeekly: [.init(day: "friday", items: [cooking])], version: 2)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("テンプレートが無いときに作ると、空のテンプレートを編集する画面になる")
    func createTemplate() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settled(.templateNone)

        // Act

        try await driver.performAndSettle("createTemplate")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkTemplate,
            availableActions: [addHouseworkAction, closeAction, removeAdsAction],
            houseworkTemplate: .init(content: "editing", showsAd: true)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("未保存の変更があるまま閉じると確認を出し、閉じると画面を閉じて操作を受け付けない")
    func closeWithUnsavedChanges() async throws {
        // Arrange

        let driver = try await BehaviorDriver.settled(.templateWeekly)
        try driver.perform("deleteMonthly", ["id": "drain"])
        try driver.perform("close")

        // Act

        try driver.perform("confirmClose")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkTemplate,
            availableActions: [],
            houseworkTemplate: .init(
                content: "editing",
                weekly: weeklyTemplate().weekly,
                hasUnsavedChanges: true,
                version: 1,
                showsAd: true,
                isDismissed: true
            )
        )
        #expect(driver.snapshot == expected)
    }

}

// MARK: - 期待値

private extension HouseworkTemplateBehaviorTests {

    var laundry: HouseworkTemplateItemSnapshot {
        .init(id: "laundry", title: "洗濯", point: 10)
    }

    var cleaning: HouseworkTemplateItemSnapshot {
        .init(id: "cleaning", title: "掃除", point: 20)
    }

    var drain: HouseworkTemplateMonthlySnapshot {
        .init(dayOfMonth: 1, item: .init(id: "drain", title: "排水口の掃除", point: 15))
    }

    /// template-weeklyのテンプレート（月曜に洗濯・掃除、木曜に洗濯、毎月1日に排水口の掃除）
    func weeklyTemplate(
        extraWeekly: [HouseworkTemplateDaySnapshot] = [],
        version: Int = 1,
        activeEditorIds: [String] = []
    ) -> HouseworkTemplateSnapshot {
        .init(
            content: "editing",
            weekly: [
                .init(day: "monday", items: [laundry, cleaning]),
                .init(day: "thursday", items: [laundry]),
            ] + extraWeekly,
            monthly: [drain],
            version: version,
            activeEditorIds: activeEditorIds,
            showsAd: true
        )
    }

    var addHouseworkAction: ActionDescriptor {
        .init(name: "addHousework", summary: "「家事を追加」を押す（追加のモーダルを出す）")
    }

    var closeAction: ActionDescriptor {
        .init(name: "close", summary: "閉じるボタンを押す（未保存の変更があれば確認を出す）")
    }

    var removeAdsAction: ActionDescriptor {
        .init(name: "removeAds", summary: "広告の「広告を消す」を押す（ペイウォールを出す）")
    }

    /// 曜日の家事と毎月の家事があるテンプレートの一覧で、実行できる操作
    func templateListActions(hasUnsavedChanges: Bool = false) -> [ActionDescriptor] {
        var actions = [
            addHouseworkAction,
            ActionDescriptor(name: "openHousework", summary: "家事を押す（詳細を開く）", arguments: ["id"]),
            ActionDescriptor(name: "editHousework", summary: "家事のメニューで「編集」を押す（編集のモーダルを出す）", arguments: ["id"]),
            ActionDescriptor(
                name: "deleteFromDay",
                summary: "曜日の家事のメニューで「削除」を押す（その曜日からだけ外す）",
                arguments: ["id", "day"]
            ),
            ActionDescriptor(
                name: "moveToDay",
                summary: "曜日の家事を別の曜日へドラッグする（その曜日にも登録する）",
                arguments: ["id", "day"]
            ),
            ActionDescriptor(name: "deleteMonthly", summary: "毎月の家事のメニューで「削除」を押す", arguments: ["id"]),
        ]
        if hasUnsavedChanges {
            actions += [
                ActionDescriptor(name: "reset", summary: "「元に戻す」を押す（戻すかの確認を出す）"),
                ActionDescriptor(name: "save", summary: "保存ボタンを押す"),
            ]
        }
        return actions + [closeAction, removeAdsAction]
    }

    var templateDetailActions: [ActionDescriptor] {
        [
            ActionDescriptor(name: "edit", summary: "「編集」を押す（編集のモーダルを出す）"),
            ActionDescriptor(name: "delete", summary: "「削除」を押す（家事ごと消して詳細を閉じる）"),
            ActionDescriptor(name: "back", summary: "戻るボタンを押す（一覧へ戻る）"),
        ]
    }

    var conflictActions: [ActionDescriptor] {
        [
            ActionDescriptor(name: "confirmDiscard", summary: "競合の確認で「破棄」を押す（最新の内容を読み直す）"),
            ActionDescriptor(name: "cancelDiscard", summary: "競合の確認で「キャンセル」を押す"),
        ]
    }

    /// 毎週の家事を入力している追加・編集モーダルで、実行できる操作
    func templateItemEditActions(canConfirm: Bool = false) -> [ActionDescriptor] {
        var actions = [
            ActionDescriptor(name: "inputTitle", summary: "家事名を入力する（入力欄の内容を置き換える）", arguments: ["title"]),
            ActionDescriptor(name: "selectPoint", summary: "ポイントを選ぶ（1〜100）", arguments: ["point"]),
            ActionDescriptor(
                name: "selectRecurrence",
                summary: "繰り返し方の種類を選ぶ（daily・weekly・monthly）",
                arguments: ["kind"]
            ),
            ActionDescriptor(name: "toggleWeekday", summary: "曜日の選択を切り替える", arguments: ["day"]),
            ActionDescriptor(name: "openMemo", summary: "「メモ」を押す（メモの編集シートを出す）"),
        ]
        if canConfirm {
            actions.append(ActionDescriptor(name: "confirm", summary: "確定ボタンを押す"))
        }
        return actions + [
            ActionDescriptor(name: "close", summary: "閉じるボタンを押す（入力を破棄して閉じる）"),
            ActionDescriptor(name: "dismiss", summary: "モーダルを下へスワイプして閉じる"),
        ]
    }

}

private extension BehaviorDriver {

    /// シナリオを組み立て、CLIと同じく、画面を開いたときの処理（Storeの初期設定と編集の開始）が終わるまで待つ
    static func settled(_ scenario: Scenario) async throws -> BehaviorDriver {
        let driver = try await BehaviorDriver(scenario)
        await driver.introspector.settle()
        return driver
    }

}
