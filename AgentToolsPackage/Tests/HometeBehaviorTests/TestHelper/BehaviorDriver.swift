//
//  BehaviorDriver.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// CLIと同じ`AppIntrospector`を通して、シナリオのアプリを操作する
@MainActor
struct BehaviorDriver {

    let introspector: AppIntrospector
    /// テストが終わるまで、端末内の保存先を残す
    private let environment: ScenarioEnvironment

    var backend: FixtureHouseworkBackend {
        environment.backend
    }

    var profileBackend: FixtureProfileBackend {
        environment.profileBackend
    }

    init(_ scenario: Scenario) {
        environment = scenario.makeEnvironment(storage: .inMemory())
        introspector = AppIntrospector(session: environment.session)
    }

    var snapshot: AppSnapshot {
        introspector.snapshot()
    }

    /// 操作を実行する。非同期の処理は待たない
    func perform(_ action: String, _ arguments: [String: String] = [:]) throws {
        try introspector.perform(ActionRequest(action: action, arguments: arguments))
    }

    /// 操作を実行し、非同期の処理が終わるまで待つ
    func performAndSettle(_ action: String, _ arguments: [String: String] = [:]) async throws {
        try perform(action, arguments)
        await introspector.settle()
    }

}

/// 「今日の家事」で実行できる操作
func todayActions(hasIncomplete: Bool) -> [ActionDescriptor] {
    guard hasIncomplete else { return [] }
    return [ActionDescriptor(name: "complete", summary: "家事の「完了にする」を押す（完了にするシートを出す）", arguments: ["id"])]
}

/// 完了にするシートで実行できる操作
func completionActions(completed: Bool = false, hasError: Bool = false) -> [ActionDescriptor] {
    var actions: [ActionDescriptor] = []
    if !completed {
        actions += [
            ActionDescriptor(name: "selectEffort", summary: "頑張り度を選ぶ（normal・hard・veryHard）", arguments: ["effort"]),
            ActionDescriptor(name: "toggleMember", summary: "担当者の選択を切り替える", arguments: ["userId"]),
            ActionDescriptor(name: "save", summary: "完了ボタンを押す"),
            ActionDescriptor(name: "close", summary: "閉じるボタンを押す"),
        ]
    }
    actions.append(ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる"))
    if completed {
        actions.append(ActionDescriptor(name: "finishPraise", summary: "ほめる演出を見せ終える"))
    }
    if hasError {
        actions.append(ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる"))
    }
    return actions
}

/// メモの編集シートを開く元の画面（代役）で実行できる操作
let memoEditHostActions = [ActionDescriptor(name: "openMemo", summary: "「メモ」を押す（メモの編集シートを出す）")]

/// メモの編集シートで、確認・ペイウォールを出していないときに実行できる操作
/// - Parameters:
///   - hasItems: チェックリストに項目があるか
///   - canSave: 保存できるか（変更があり、上限を超えていない）
///   - hasChanges: 編集前から変わっているか。変わっていれば下へのスワイプで閉じられない
///   - showsUpgradeGuide: 無料プランで上限を超えているか
func memoEditActions(
    hasItems: Bool = false,
    canSave: Bool = false,
    hasChanges: Bool = false,
    showsUpgradeGuide: Bool = false
) -> [ActionDescriptor] {
    var actions = [
        ActionDescriptor(name: "inputText", summary: "テキストを入力する（入力欄の内容を置き換える）", arguments: ["text"]),
        ActionDescriptor(name: "addItem", summary: "「項目を追加」を押す（空の項目を末尾に足す）"),
    ]
    if hasItems {
        actions += [
            ActionDescriptor(name: "editItem", summary: "チェックリストの項目名を入力する", arguments: ["id", "title"]),
            ActionDescriptor(name: "removeItem", summary: "チェックリストの項目を削除する", arguments: ["id"]),
        ]
    }
    if showsUpgradeGuide {
        actions.append(ActionDescriptor(name: "showPremium", summary: "上限の案内で「プレミアムプランを見る」を押す"))
    }
    if canSave {
        actions.append(ActionDescriptor(name: "save", summary: "保存ボタンを押す"))
    }
    actions.append(ActionDescriptor(name: "close", summary: "閉じるボタンを押す（変更があれば破棄の確認を出す）"))
    if !hasChanges {
        actions.append(ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる"))
    }
    return actions
}

/// メモの編集シートで、破棄の確認を出しているときに実行できる操作
let discardConfirmActions = [
    ActionDescriptor(name: "confirmDiscard", summary: "破棄の確認で「破棄する」を押す"),
    ActionDescriptor(name: "cancelDiscard", summary: "破棄の確認を、破棄せずに閉じる"),
]
