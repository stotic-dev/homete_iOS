//
//  HouseworkTemplateFailureBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事テンプレートの画面で、テンプレートの取得・保存に失敗したとき
///
/// 失敗の注入はfixture（`FixtureHouseworkTemplateBackend`）でしか作れない（`Scenario.requiresFixture`）
@MainActor
@Suite(.supported(by: .templateLoadFailsOnce))
struct HouseworkTemplateFailureBehaviorTests {

    @Test("テンプレートを取得できなければ、読み込めなかった画面を出し、再読み込み・閉じる・広告の操作だけが並ぶ")
    func loadFails() async throws {
        // Act

        let driver = try await settledTemplateDriver(.templateLoadFailsOnce)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkTemplate,
            availableActions: [
                ActionDescriptor(name: "retry", summary: "「再読み込み」を押す"),
                closeAction,
                removeAdsAction,
            ],
            houseworkTemplate: .init(content: "loadFailed", loadError: "noNetwork", showsAd: true)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("読み込めなかった画面で再読み込みすると、テンプレートを取得し直して編集を始める")
    func retry() async throws {
        // Arrange

        let driver = try await settledTemplateDriver(.templateLoadFailsOnce)

        // Act

        try await driver.performAndSettle("retry")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkTemplate,
            availableActions: listActions(hasUnsavedChanges: false),
            houseworkTemplate: weeklyTemplate(weekly: [
                .init(day: "monday", items: [laundry, cleaning]),
                .init(day: "thursday", items: [laundry]),
            ])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("保存に失敗すると、変更を残したままエラーを出し、閉じる操作だけが並ぶ")
    func saveFails() async throws {
        // Arrange

        let driver = try await settledTemplateDriver(.templateSaveFailsOnce)
        try driver.perform("deleteFromDay", ["id": "laundry", "day": "thursday"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkTemplate,
            availableActions: [ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる")],
            houseworkTemplate: weeklyTemplate(
                weekly: [.init(day: "monday", items: [laundry, cleaning])],
                hasUnsavedChanges: true,
                error: "noNetwork"
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("保存のエラーを閉じると、変更を残したまま、元に戻す・保存の操作が並び直す")
    func dismissSaveError() async throws {
        // Arrange

        let driver = try await settledTemplateDriver(.templateSaveFailsOnce)
        try driver.perform("deleteFromDay", ["id": "laundry", "day": "thursday"])
        try await driver.performAndSettle("save")

        // Act

        try driver.perform("dismissError")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkTemplate,
            availableActions: listActions(hasUnsavedChanges: true),
            houseworkTemplate: weeklyTemplate(
                weekly: [.init(day: "monday", items: [laundry, cleaning])],
                hasUnsavedChanges: true
            )
        )
        #expect(driver.snapshot == expected)
    }

}

// MARK: - 期待値

private extension HouseworkTemplateFailureBehaviorTests {

    var laundry: HouseworkTemplateItemSnapshot {
        .init(id: "laundry", title: "洗濯", point: 10)
    }

    var cleaning: HouseworkTemplateItemSnapshot {
        .init(id: "cleaning", title: "掃除", point: 20)
    }

    var closeAction: ActionDescriptor {
        .init(name: "close", summary: "閉じるボタンを押す（未保存の変更があれば確認を出す）")
    }

    var removeAdsAction: ActionDescriptor {
        .init(name: "removeAds", summary: "広告の「広告を消す」を押す（ペイウォールを出す）")
    }

    /// template-weeklyと同じテンプレートを編集している画面（毎月1日に排水口の掃除）
    func weeklyTemplate(
        weekly: [HouseworkTemplateDaySnapshot],
        hasUnsavedChanges: Bool = false,
        error: String? = nil
    ) -> HouseworkTemplateSnapshot {
        .init(
            content: "editing",
            weekly: weekly,
            monthly: [.init(dayOfMonth: 1, item: .init(id: "drain", title: "排水口の掃除", point: 15))],
            hasUnsavedChanges: hasUnsavedChanges,
            version: 1,
            showsAd: true,
            error: error
        )
    }

    /// 曜日の家事と毎月の家事があるテンプレートの一覧で、実行できる操作
    func listActions(hasUnsavedChanges: Bool) -> [ActionDescriptor] {
        var actions = [
            ActionDescriptor(name: "addHousework", summary: "「家事を追加」を押す（追加のモーダルを出す）"),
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

    /// シナリオを組み立て、CLIと同じく、画面を開いたときの処理（Storeの初期設定と編集の開始）が終わるまで待つ
    func settledTemplateDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
        let driver = try await BehaviorDriver(scenario)
        await driver.introspector.settle()
        return driver
    }

}
