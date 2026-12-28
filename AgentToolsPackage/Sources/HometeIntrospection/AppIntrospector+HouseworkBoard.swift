//
//  AppIntrospector+HouseworkBoard.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 家事ボードと、そこから開くシートの状態・操作（今日の未完了の家事の一覧と共通の行の操作は`AppIntrospector+IncompleteHouseworkList.swift`）
///
/// ここではActionへ渡すだけにし、判断は`HouseworkBoardViewModel`に任せる。
/// 家事の登録・ありがとう・手伝った人の追加のシートと、家事テンプレート・ペイウォールの全画面の画面は、
/// 中身をこのViewModelが持たないので閉じる操作だけを並べる。家事詳細のpushは並べない（家事詳細は`detail`のシナリオで動かす）。
extension AppIntrospector {

    static let houseworkBoardActionNames: Set<String> = [
        "selectDate", "selectTab", "openCalendar", "selectCalendarDate", "showPremium", "openTemplate", "add",
        "startSelecting", "stopSelecting", "toggleSelection", "bulk", "complete", "sendThanks", "menu", "retry",
        "confirmPostpone", "cancelPostpone", "dismissError", "dismiss", "close", "closePaywall", "closeTemplate",
        "selectMember", "request",
    ]

    // MARK: - 家事ボード

    func houseworkBoardSnapshot(
        _ board: HouseworkBoardViewModel,
        calendar: Calendar,
        actions: [ActionDescriptor]
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: houseworkBoardScreen(board),
            availableActions: actions,
            houseworkComplete: board.completion.map(HouseworkCompleteSnapshot.init),
            houseworkRequest: board.request.map(HouseworkRequestSnapshot.init),
            houseworkBoard: HouseworkBoardSnapshot(board, calendar: calendar)
        )
    }

    func houseworkBoardScreen(_ board: HouseworkBoardViewModel) -> ScreenName {
        if board.completion != nil {
            return .houseworkComplete
        }
        if board.request != nil {
            return .houseworkRequest
        }
        switch board.state.sheet?.kind {
        case .register:
            return .houseworkRegister

        case .thanks:
            return .houseworkThanks

        case .addHelper:
            return .houseworkAddHelper

        case .datePicker:
            return .houseworkBoardDatePicker

        case nil:
            return .houseworkBoard
        }
    }

    func houseworkBoardActions(_ board: HouseworkBoardViewModel, calendar: Calendar) -> [AvailableAction] {
        if let completion = board.completion {
            return completionActions(completion) { board.send(.completionDismissed) }
        }
        if let request = board.request {
            return requestActions(request) { board.send(.requestDismissed) }
        }
        if let sheet = board.state.sheet {
            return boardSheetActions(sheet.kind, board: board, calendar: calendar)
        }
        if let modalActions = boardModalActions(board) {
            return modalActions
        }
        if board.loadFailure != nil {
            return [
                AvailableAction("retry", summary: "「再読み込み」を押す") { _ in board.send(.retryTapped) },
            ]
        }
        // 選択モードでも日付の見出しとタブは出たままなので、差し替えるのはナビゲーションバーと行の操作だけ
        let headerActions = boardHeaderActions(board, calendar: calendar)
        if board.state.isSelecting {
            return headerActions + boardSelectingActions(board)
        }
        return headerActions + boardDefaultActions(board) + boardRowActions(board)
    }

}

private extension AppIntrospector {

    /// シートを出している間の操作
    /// - Note: iOSではシートを閉じ始めた後、閉じきると`sheetDisappeared`が届くので、続けて送る
    func boardSheetActions(
        _ kind: HouseworkBoardViewModel.SheetKind,
        board: HouseworkBoardViewModel,
        calendar: Calendar
    ) -> [AvailableAction] {
        let dismiss = AvailableAction("dismiss", summary: "シートを下へスワイプして閉じる") { _ in
            board.send(.sheetDismissed)
            board.send(.sheetDisappeared(kind))
        }
        guard kind == .datePicker else { return [dismiss] }
        let dateList = board.state.dateList
        var actions = [
            AvailableAction(
                "selectCalendarDate",
                summary: "カレンダーで日を選ぶ（yyyy-MM-dd。houseworkBoard.selectableDateRange の範囲の日）",
                arguments: ["date"]
            ) { arguments throws(IntrospectionError) in
                let date = try Self.boardDate(arguments, in: dateList, calendar: calendar)
                board.send(.datePickerDateSelected(date))
                board.send(.sheetDisappeared(.datePicker))
            },
        ]
        if dateList.hasStorageLimit {
            actions.append(AvailableAction("showPremium", summary: "カレンダーの「上限を増やす」を押す") { _ in
                board.send(.datePickerStorageLimitTapped)
                board.send(.sheetDisappeared(.datePicker))
            })
        }
        actions.append(AvailableAction("close", summary: "閉じるボタンを押す") { _ in
            board.send(.sheetDismissed)
            board.send(.sheetDisappeared(.datePicker))
        })
        return actions + [dismiss]
    }

    // swiftlint:disable discouraged_optional_collection
    /// 全画面の画面・通信中の表示・アラートを出している間の操作。出していなければ`nil`
    /// - Note: 通信中は何も押せない（空の配列）ことと、出していない（`nil`）ことを分ける
    func boardModalActions(_ board: HouseworkBoardViewModel) -> [AvailableAction]? {
        switch board.state.fullScreen {
        case .paywall:
            return [AvailableAction("closePaywall", summary: "ペイウォールを閉じる") { _ in board.send(.fullScreenDismissed) }]

        case .houseworkTemplate:
            return [
                AvailableAction("closeTemplate", summary: "家事テンプレートの画面を閉じる") { _ in
                    board.send(.fullScreenDismissed)
                },
            ]

        case nil:
            break
        }
        // 再読み込み中は、全画面の通信中の表示で操作できない
        if board.state.isReloading {
            return []
        }
        if board.state.error != nil {
            return [AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in board.send(.errorDismissed) }]
        }
        return quickActionModalActions(board.quickActions)
    }

    // swiftlint:enable discouraged_optional_collection

    /// 選択モードでないときの、日付の一覧・タブ・ナビゲーションバー・追加ボタン
    /// 日付の見出し・タブの操作。選択モードでも並ぶ
    func boardHeaderActions(_ board: HouseworkBoardViewModel, calendar: Calendar) -> [AvailableAction] {
        let dateList = board.state.dateList
        var actions = [
            AvailableAction(
                "selectDate",
                summary: "日付の一覧で日を押す（yyyy-MM-dd。houseworkBoard.selectableDateRange の範囲の日。両端の選べない日は押せない）",
                arguments: ["date"]
            ) { arguments throws(IntrospectionError) in
                let date = try Self.boardDate(arguments, in: dateList, calendar: calendar)
                board.send(.dateSelected(date))
            },
            AvailableAction(
                "selectTab",
                summary: "タブを切り替える（incomplete・completed）",
                arguments: ["tab"]
            ) { arguments throws(IntrospectionError) in
                let name = arguments["tab", default: ""]
                guard let state = SnapshotName.boardTabs.first(where: { $0.name == name })?.state else {
                    throw IntrospectionError(code: .invalidArguments, message: "tab は incomplete・completed のどちらかです")
                }
                board.send(.stateSelected(state))
            },
            AvailableAction("openCalendar", summary: "年月ラベルを押す（日付を選ぶカレンダーを出す）") { _ in
                board.send(.yearMonthTapped)
            },
        ]
        if dateList.hasStorageLimit {
            actions.append(AvailableAction("showPremium", summary: "日付の一覧の「上限を増やす」を押す") { _ in
                board.send(.storageLimitTapped)
            })
        }
        return actions
    }

    /// 選択モードでないときのナビゲーションバー・追加ボタンの操作
    func boardDefaultActions(_ board: HouseworkBoardViewModel) -> [AvailableAction] {
        [
            AvailableAction("startSelecting", summary: "「選択」を押す（複数選択のモードに入る）") { _ in
                board.send(.selectingChanged(true))
            },
            AvailableAction("openTemplate", summary: "家事テンプレートのボタンを押す") { _ in
                board.send(.houseworkTemplateTapped)
            },
            AvailableAction("add", summary: "追加ボタンを押す（家事の登録のシートを出す）") { _ in
                board.send(.addTapped)
            },
        ]
    }

    /// 家事の行の「完了にする」・ハート・メニュー。押せる行があるときだけ並べる
    func boardRowActions(_ board: HouseworkBoardViewModel) -> [AvailableAction] {
        let items = board.boardList.items(matching: board.state.selectedState)
        let ownUserId = board.context.account.id
        var actions: [AvailableAction] = []
        // 「完了にする」は、表示中のタブの未完了の家事にだけ出る
        let completableIds = Set(items.filter { $0.state == .incomplete }.map(\.id))
        if !completableIds.isEmpty {
            actions.append(AvailableAction(
                "complete",
                summary: "未完了の家事の「完了にする」を押す（完了にするシートを出す）",
                arguments: ["id"]
            ) { arguments throws(IntrospectionError) in
                let id = arguments["id", default: ""]
                guard completableIds.contains(id) else {
                    throw IntrospectionError(code: .invalidArguments, message: "id \(id) の家事には「完了にする」が出ていません")
                }
                board.send(.completeTapped(id: id))
            })
        }
        // ハートは、完了の家事でまだありがとうを伝えていないものに出す
        let thankableItems = items.filter {
            $0.state == .completed && HouseworkThanksStatus.make(item: $0, ownUserId: ownUserId) == .notSent
        }
        let thankableIds = Set(thankableItems.map(\.id))
        if !thankableIds.isEmpty {
            actions.append(AvailableAction(
                "sendThanks",
                summary: "完了の家事のハートを押す（メッセージを書かずにありがとうを伝える）",
                arguments: ["id"]
            ) { arguments throws(IntrospectionError) in
                let id = arguments["id", default: ""]
                guard thankableIds.contains(id) else {
                    throw IntrospectionError(code: .invalidArguments, message: "id \(id) の家事にはハートが出ていません")
                }
                board.send(.thanksTapped(id: id))
            })
        }
        actions += boardOpenDetailActions(board, ids: items.map(\.id))
        if items.contains(where: { !board.menuActions(for: $0).isEmpty }) {
            actions.append(menuAction(items: items, menuActions: board.menuActions(for:)) { action, id in
                board.send(.menuActionSelected(action, id: id))
            })
        }
        return actions
    }

    /// 家事の行を押す（家事詳細をボードの上に重ねる）。行が並んでいるときだけ並べる
    func boardOpenDetailActions(_ board: HouseworkBoardViewModel, ids: [String]) -> [AvailableAction] {
        guard !ids.isEmpty else { return [] }
        let idSet = Set(ids)
        return [
            AvailableAction(
                "openDetail",
                summary: "家事の行を押す（家事詳細を開く）",
                arguments: ["id"]
            ) { arguments throws(IntrospectionError) in
                let id = arguments["id", default: ""]
                guard idSet.contains(id) else {
                    throw IntrospectionError(code: .invalidArguments, message: "id \(id) の家事は並んでいません")
                }
                board.send(.itemTapped(id: id))
            },
        ]
    }

    func boardSelectingActions(_ board: HouseworkBoardViewModel) -> [AvailableAction] {
        let selection = board.selection
        var actions = [
            AvailableAction("stopSelecting", summary: "左上の閉じるボタンを押す（複数選択のモードを抜ける）") { _ in
                board.send(.selectingChanged(false))
            },
        ]
        if selection.items.contains(where: selection.isSelectable) {
            actions.append(AvailableAction(
                "toggleSelection",
                summary: "家事を選ぶ・選ぶのをやめる（選べる家事だけ）",
                arguments: ["id"]
            ) { arguments throws(IntrospectionError) in
                let id = arguments["id", default: ""]
                guard let item = selection.items.first(where: { $0.id == id }), selection.isSelectable(item) else {
                    throw IntrospectionError(code: .invalidArguments, message: "id \(id) の家事は選べません")
                }
                var ids = board.state.selectedIds
                if ids.contains(id) {
                    ids.remove(id)
                } else {
                    ids.insert(id)
                }
                board.send(.selectionChanged(ids))
            })
        }
        let bulkActions = selection.availableActions
        if !bulkActions.isEmpty {
            let names = bulkActions.map(SnapshotName.quickAction)
            actions.append(AvailableAction(
                "bulk",
                summary: "選んだ家事にまとめて操作する（houseworkBoard.bulkActions のどれか）",
                arguments: ["action"]
            ) { arguments throws(IntrospectionError) in
                let name = arguments["action", default: ""]
                guard let action = SnapshotName.quickAction(named: name), bulkActions.contains(action) else {
                    throw IntrospectionError(code: .invalidArguments, message: "action は \(names) のどれかです")
                }
                board.send(.bulkActionTapped(action))
            })
        }
        actions.append(AvailableAction("add", summary: "追加ボタンを押す（家事の登録のシートを出す）") { _ in
            board.send(.addTapped)
        })
        return actions
    }

    /// `yyyy-MM-dd`の日付を読み、iOSで選べる日だけを受け付ける
    /// 日付の一覧・カレンダーで選ぶ日。選べる範囲（`selectableDateRange`）の外は拒否する
    static func boardDate(
        _ arguments: [String: String],
        in dateList: HouseworkDateList,
        calendar: Calendar
    ) throws(IntrospectionError) -> Date {
        let name = arguments["date", default: ""]
        guard let date = SnapshotName.day(named: name, calendar: calendar) else {
            throw IntrospectionError(
                code: .invalidArguments,
                message: "date \(name) は yyyy-MM-dd の形の、実在する日で指定してください"
            )
        }
        let range = dateList.selectableRange(calendar: calendar)
        guard range.contains(date) else {
            let start = SnapshotName.day(range.lowerBound, calendar: calendar)
            let end = SnapshotName.day(range.upperBound, calendar: calendar)
            throw IntrospectionError(code: .invalidArguments, message: "date \(name) は選べません（\(start)〜\(end)）")
        }
        return date
    }

}

@MainActor
public extension AgentSession.Root {

    /// 家事ボード。家事の行から開く家事詳細は、ボードの上に重ねる（doc/adr/0086）
    /// - Parameters:
    ///   - calendar: 日付を`yyyy-MM-dd`で読み書きするのに使う
    ///   - detail: pushした家事から家事詳細を作る（iOSの`navigationDestination`）
    static func houseworkBoard(
        _ board: HouseworkBoardViewModel,
        calendar: Calendar,
        detail: @escaping PushDestination<HouseworkBoardItem>
    ) -> Self {
        .pushing(
            onto: Self(
                screen: { $0.houseworkBoardScreen(board) },
                snapshot: { $0.houseworkBoardSnapshot(board, calendar: calendar, actions: $1) },
                actions: { $0.houseworkBoardActions(board, calendar: calendar) },
                // 完了にするシート・ボードのシート・全画面・アラートを出している間はタブバーを押せない
                coversTabBar: { introspector in
                    board.completion != nil || board.request != nil || board.state.sheet != nil
                        || introspector.boardModalActions(board) != nil
                },
                // 家事ボードの`.task`の`.appeared`（購読中なら購読し直さない）。全画面の下では隠れる。
                // iOSの`.task`は詳細をpushしたままでもやり直すが、購読中は何もしないので、詳細の下で隠れても変わらない
                visibleLifecycles: { _ in
                    guard board.state.fullScreen == nil else { return [] }
                    return [ScreenLifecycle(board, appeared: { board.send(.appeared) })]
                }
            ),
            path: { board.state.detailPath },
            // iOSでは戻るボタンで`NavigationStack`がpathを縮め、ViewModelへ伝える
            pop: { board.send(.detailPathChanged(Array(board.state.detailPath.dropLast()))) },
            destination: detail
        )
    }

}
