//
//  AppIntrospector+HouseworkBoard.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 家事ボード・今日の未完了の家事の一覧と、そこから開くシートの状態・操作
///
/// ここではActionへ渡すだけにし、判断は`HouseworkBoardViewModel`・`IncompleteHouseworkListViewModel`に任せる。
/// 家事の登録・ありがとう・手伝った人の追加のシートと、家事テンプレート・ペイウォールの全画面の画面は、
/// 中身をこのViewModelが持たないので閉じる操作だけを並べる。家事詳細のpushは並べない（家事詳細は`detail`のシナリオで動かす）。
extension AppIntrospector {

    static let houseworkBoardActionNames: Set<String> = [
        "selectDate", "selectTab", "openCalendar", "selectCalendarDate", "showPremium", "openTemplate", "add",
        "startSelecting", "stopSelecting", "toggleSelection", "bulk", "complete", "sendThanks", "menu", "retry",
        "confirmPostpone", "cancelPostpone", "dismissError", "dismiss", "close", "closePaywall", "closeTemplate",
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
            houseworkBoard: HouseworkBoardSnapshot(board, calendar: calendar)
        )
    }

    func houseworkBoardScreen(_ board: HouseworkBoardViewModel) -> ScreenName {
        if board.completion != nil {
            return .houseworkComplete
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
        if board.state.isSelecting {
            return boardSelectingActions(board)
        }
        return boardDefaultActions(board, calendar: calendar) + boardRowActions(board)
    }

    // MARK: - 今日の未完了の家事の一覧

    func incompleteHouseworkListSnapshot(
        _ list: IncompleteHouseworkListViewModel,
        calendar: Calendar,
        actions: [ActionDescriptor]
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: list.completion == nil ? .incompleteHouseworkList : .houseworkComplete,
            availableActions: actions,
            houseworkComplete: list.completion.map(HouseworkCompleteSnapshot.init),
            incompleteHouseworkList: IncompleteHouseworkListSnapshot(list, calendar: calendar)
        )
    }

    func incompleteHouseworkListActions(_ list: IncompleteHouseworkListViewModel) -> [AvailableAction] {
        if let completion = list.completion {
            return completionActions(completion) { list.send(.completionDismissed) }
        }
        if let actions = quickActionModalActions(list.quickActions) {
            return actions
        }
        let items = list.summary.incompleteItems
        guard !items.isEmpty else { return [] }
        return [
            AvailableAction("complete", summary: "家事の「完了にする」を押す（完了にするシートを出す）", arguments: ["id"]) { arguments in
                list.send(.completeTapped(id: arguments["id", default: ""]))
            },
            menuAction(items: items, menuActions: list.menuActions(for:)) { action, id in
                list.send(.menuActionSelected(action, id: id))
            },
        ]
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
                summary: "カレンダーで日を選ぶ（yyyy-MM-dd。houseworkBoard.dates の範囲で、未来は7日先まで）",
                arguments: ["date"]
            ) { arguments throws(IntrospectionError) in
                let date = try Self.boardDate(arguments, calendar: calendar) {
                    dateList.selectableRange(calendar: calendar).contains($0)
                }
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

    /// 行のクイックアクションの、まわす前の確認・エラーのアラートを出している間の操作。出していなければ`nil`
    func quickActionModalActions(_ quickActions: HouseworkQuickActionViewModel) -> [AvailableAction]? {
        if let confirmation = quickActions.state.postponeConfirmation {
            return [
                AvailableAction("confirmPostpone", summary: "確認のアラートで「まわす」「まとめる」を押す") { _ in
                    quickActions.send(.postponeConfirmed(confirmation))
                },
                AvailableAction("cancelPostpone", summary: "確認のアラートで「キャンセル」を押す") { _ in
                    quickActions.send(.postponeConfirmationDismissed)
                },
            ]
        }
        if quickActions.state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    quickActions.send(.errorDismissed)
                },
            ]
        }
        return nil
    }

    // swiftlint:enable discouraged_optional_collection

    /// 選択モードでないときの、日付の一覧・タブ・ナビゲーションバー・追加ボタン
    func boardDefaultActions(_ board: HouseworkBoardViewModel, calendar: Calendar) -> [AvailableAction] {
        let dateList = board.state.dateList
        var actions = [
            AvailableAction(
                "selectDate",
                summary: "日付の一覧で日を押す（yyyy-MM-dd。houseworkBoard.dates のどれか）",
                arguments: ["date"]
            ) { arguments throws(IntrospectionError) in
                let date = try Self.boardDate(arguments, calendar: calendar) { date in
                    dateList.items.contains { calendar.isDate($0.date, inSameDayAs: date) }
                }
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
        actions += [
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
        return actions
    }

    /// 家事の行の「完了にする」・ハート・メニュー。押せる行があるときだけ並べる
    func boardRowActions(_ board: HouseworkBoardViewModel) -> [AvailableAction] {
        let items = board.boardList.items(matching: board.state.selectedState)
        let ownUserId = board.context.account.id
        var actions: [AvailableAction] = []
        if items.contains(where: { $0.state == .incomplete }) {
            actions.append(AvailableAction(
                "complete",
                summary: "未完了の家事の「完了にする」を押す（完了にするシートを出す）",
                arguments: ["id"]
            ) { arguments in
                board.send(.completeTapped(id: arguments["id", default: ""]))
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
        if items.contains(where: { !board.menuActions(for: $0).isEmpty }) {
            actions.append(menuAction(items: items, menuActions: board.menuActions(for:)) { action, id in
                board.send(.menuActionSelected(action, id: id))
            })
        }
        return actions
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

    /// 行のメニュー（長押し・その他ボタン）で操作を選ぶ
    func menuAction(
        items: [HouseworkBoardItem],
        menuActions: @escaping @MainActor (HouseworkBoardItem) -> [HouseworkQuickAction],
        send: @escaping @MainActor (HouseworkQuickAction, String) -> Void
    ) -> AvailableAction {
        AvailableAction(
            "menu",
            summary: "家事の行のメニューで操作を選ぶ（action はその行の menuActions のどれか）",
            arguments: ["id", "action"]
        ) { arguments throws(IntrospectionError) in
            let id = arguments["id", default: ""]
            let name = arguments["action", default: ""]
            guard let item = items.first(where: { $0.id == id }) else {
                throw IntrospectionError(code: .invalidArguments, message: "id \(id) の家事は一覧にありません")
            }
            let available = menuActions(item)
            guard let action = SnapshotName.quickAction(named: name), available.contains(action) else {
                throw IntrospectionError(
                    code: .invalidArguments,
                    message: "action は \(available.map(SnapshotName.quickAction)) のどれかです"
                )
            }
            send(action, id)
        }
    }

    /// `yyyy-MM-dd`の日付を読み、iOSで選べる日だけを受け付ける
    static func boardDate(
        _ arguments: [String: String],
        calendar: Calendar,
        isSelectable: (Date) -> Bool
    ) throws(IntrospectionError) -> Date {
        let name = arguments["date", default: ""]
        guard let date = SnapshotName.day(named: name, calendar: calendar) else {
            throw IntrospectionError(
                code: .invalidArguments,
                message: "date \(name) は yyyy-MM-dd の形の、実在する日で指定してください"
            )
        }
        guard isSelectable(date) else {
            throw IntrospectionError(code: .invalidArguments, message: "date \(name) は選べません")
        }
        return date
    }

}
