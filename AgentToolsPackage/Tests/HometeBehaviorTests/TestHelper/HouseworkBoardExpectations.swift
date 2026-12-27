//
//  HouseworkBoardExpectations.swift
//  AgentToolsPackage
//

import Foundation
import HometeIntrospection
import HometeScenarioSupport

// 家事ボード・未完了の家事の一覧の行動テストで、期待するスナップショットを組み立てる

/// シナリオを組み立て、CLIと同じく、画面を開いたときの処理（遡って家事を取る）が終わるまで待つ
@MainActor
func settledBoardDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
    let driver = try await BehaviorDriver(scenario)
    await driver.introspector.settle()
    return driver
}

/// 無料プランで今日（2026/1/1）に開いた家事ボードの、日付の一覧に並ぶ日
func freePlanBoardDates() -> [String] {
    let calendar = Scenario.calendar
    let today = Scenario.startOfToday
    return (-33 ... 10).map { offset in
        let date = calendar.date(byAdding: .day, value: offset, to: today) ?? today
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }
}

/// 無料プランで選べる日。保存期間の30日前から、7日先まで
let freePlanSelectableDateRange = HouseworkBoardSnapshot.DateRange(start: "2025-12-02", end: "2026-01-08")

func boardItem(
    _ id: String,
    title: String,
    point: Int,
    menuActions: [String],
    date: String = "2026-01-01",
    state: String = "incomplete",
    executorIds: [String] = [],
    requesteeId: String? = nil
) -> HouseworkBoardItemSnapshot {
    .init(
        id: id,
        title: title,
        point: point,
        state: state,
        date: date,
        executorIds: executorIds,
        menuActions: menuActions,
        requesteeId: requesteeId
    )
}

/// 未完了の家事の一覧（ダッシュボードからpushする）の、今日の未完了の家事のメニュー。お願いは出さない
let todayIncompleteMenu = ["complete", "postponeToTomorrow", "remove"]
/// 家事ボードの、今日のお願いしていない未完了の家事のメニュー
let boardIncompleteMenu = ["complete", "request", "postponeToTomorrow", "remove"]
let boardLaundry = boardItem("laundry", title: "洗濯", point: 10, menuActions: boardIncompleteMenu)
let boardCleaning = boardItem("cleaning", title: "掃除", point: 20, menuActions: boardIncompleteMenu)
/// 未完了の家事の一覧に並ぶ洗濯・掃除
let listLaundry = boardItem("laundry", title: "洗濯", point: 10, menuActions: todayIncompleteMenu)
let listCleaning = boardItem("cleaning", title: "掃除", point: 20, menuActions: todayIncompleteMenu)
/// パートナーが完了にした料理。自分は手伝った人に足せる
func boardCooking(
    menuActions: [String] = ["sendThanks", "addHelper", "redo", "returnToIncomplete"]
) -> HouseworkBoardItemSnapshot {
    boardItem("cooking", title: "料理", point: 30, menuActions: menuActions, state: "completed", executorIds: ["partner"])
}

let boardTrashYesterday = boardItem(
    "trash-yesterday",
    title: "ゴミ出し",
    point: 5,
    menuActions: ["complete", "request", "postponeToToday", "remove"],
    date: "2025-12-31"
)

/// 無料プランの家事ボード。指定しなかった値は、開いた直後と同じ
func freePlanBoard(
    selectedDate: String = "2026-01-01",
    pastIncompleteDates: [String] = ["2025-12-31"],
    selectedTab: String = "incomplete",
    items: [HouseworkBoardItemSnapshot] = [boardLaundry, boardCleaning],
    isSelecting: Bool = false,
    selectedIds: [String] = [],
    bulkActions: [String] = [],
    sheet: String? = nil,
    fullScreen: String? = nil,
    paywallStep: String? = nil,
    postponeConfirmation: HouseworkDetailSnapshot.PostponeConfirmation? = nil,
    thanksFeedbackCount: Int = 0,
    bulkCompletionCount: Int = 0,
    lastBulkCompletion: HouseworkBoardSnapshot.BulkCompletion? = nil,
    error: String? = nil
) -> HouseworkBoardSnapshot {
    .init(
        selectedDate: selectedDate,
        dates: freePlanBoardDates(),
        selectableDateRange: freePlanSelectableDateRange,
        hasStorageLimit: true,
        pastIncompleteDates: pastIncompleteDates,
        selectedTab: selectedTab,
        items: items,
        isSelecting: isSelecting,
        selectedIds: selectedIds,
        bulkActions: bulkActions,
        sheet: sheet,
        fullScreen: fullScreen,
        paywallStep: paywallStep,
        postponeConfirmation: postponeConfirmation,
        thanksFeedbackCount: thanksFeedbackCount,
        bulkCompletionCount: bulkCompletionCount,
        lastBulkCompletion: lastBulkCompletion,
        error: error
    )
}

/// 選択モードでない家事ボードの操作
/// - Parameters:
///   - complete: 未完了の家事が並んでいるか
///   - sendThanks: ハートを押せる家事が並んでいるか
///   - menu: メニューを出せる家事が並んでいるか
///   - openDetail: 家事が1件でも並んでいるか（行を押して家事詳細を開ける）
func boardDefaultActions(
    complete: Bool = true,
    sendThanks: Bool = false,
    menu: Bool = true,
    openDetail: Bool = true
) -> [ActionDescriptor] {
    var actions = boardHeaderActions + [
        ActionDescriptor(name: "startSelecting", summary: "「選択」を押す（複数選択のモードに入る）"),
        ActionDescriptor(name: "openTemplate", summary: "家事テンプレートのボタンを押す"),
        boardAddAction,
    ]
    if complete {
        actions.append(ActionDescriptor(
            name: "complete",
            summary: "未完了の家事の「完了にする」を押す（完了にするシートを出す）",
            arguments: ["id"]
        ))
    }
    if sendThanks {
        actions.append(ActionDescriptor(
            name: "sendThanks",
            summary: "完了の家事のハートを押す（メッセージを書かずにありがとうを伝える）",
            arguments: ["id"]
        ))
    }
    if openDetail {
        actions.append(boardOpenDetailAction)
    }
    if menu {
        actions.append(boardMenuAction)
    }
    return actions
}

let boardOpenDetailAction = ActionDescriptor(name: "openDetail", summary: "家事の行を押す（家事詳細を開く）", arguments: ["id"])

/// 日付の見出し・タブの操作（無料プラン）。選択モードでも並ぶ
let boardHeaderActions = [
    ActionDescriptor(
        name: "selectDate",
        summary: "日付の一覧で日を押す（yyyy-MM-dd。houseworkBoard.selectableDateRange の範囲の日。両端の選べない日は押せない）",
        arguments: ["date"]
    ),
    ActionDescriptor(name: "selectTab", summary: "タブを切り替える（incomplete・completed）", arguments: ["tab"]),
    ActionDescriptor(name: "openCalendar", summary: "年月ラベルを押す（日付を選ぶカレンダーを出す）"),
    ActionDescriptor(name: "showPremium", summary: "日付の一覧の「上限を増やす」を押す"),
]

let boardAddAction = ActionDescriptor(name: "add", summary: "追加ボタンを押す（家事の登録のシートを出す）")

let boardMenuAction = ActionDescriptor(
    name: "menu",
    summary: "家事の行のメニューで操作を選ぶ（action はその行の menuActions のどれか）",
    arguments: ["id", "action"]
)

let postponeConfirmationActions = [
    ActionDescriptor(name: "confirmPostpone", summary: "確認のアラートで「まわす」「まとめる」を押す"),
    ActionDescriptor(name: "cancelPostpone", summary: "確認のアラートで「キャンセル」を押す"),
]

let dismissErrorAction = ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる")
