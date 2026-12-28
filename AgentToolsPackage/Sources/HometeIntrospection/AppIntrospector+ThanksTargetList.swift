//
//  AppIntrospector+ThanksTargetList.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore

extension AppIntrospector {

    static let thanksTargetListActionNames: Set<String> = [
        "sendThanks", "openThanks", "startSelecting", "stopSelecting", "select", "deselect", "sendBulkThanks",
        "inputMessage", "send", "openPastList",
    ]

    func thanksTargetListSnapshot(_ root: AgentSession.ThanksTargetListRoot, calendar: Calendar) -> AppSnapshot {
        switch root {
        case let .today(list):
            thanksTargetListSnapshot(list, calendar: calendar)

        case let .past(list):
            thanksTargetListSnapshot(list, calendar: calendar)
        }
    }

    func thanksTargetListScreen(_ root: AgentSession.ThanksTargetListRoot) -> ScreenName {
        switch root {
        case let .today(list):
            list.thanks == nil ? .thanksTargetList : .houseworkThanks

        case let .past(list):
            list.thanks == nil ? .pastThanksTargetList : .houseworkThanks
        }
    }

    func thanksTargetListActions(_ root: AgentSession.ThanksTargetListRoot) -> [AvailableAction] {
        switch root {
        case let .today(list):
            thanksTargetListActions(list)

        case let .past(list):
            thanksTargetListActions(list)
        }
    }

    func thanksSheetDisappearedIfNeeded(_ root: AgentSession.ThanksTargetListRoot) {
        switch root {
        case let .today(list):
            thanksSheetDisappearedIfNeeded(list)

        case let .past(list):
            thanksSheetDisappearedIfNeeded(list)
        }
    }

    private func thanksTargetListSnapshot(
        _ list: ThanksTargetListViewModel<some Any>,
        calendar: Calendar
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: currentScreen,
            availableActions: availableActions().map(\.descriptor),
            thanksTargetList: ThanksTargetListSnapshot(list, calendar: calendar),
            houseworkThanks: list.thanks.map(HouseworkThanksSnapshot.init)
        )
    }

    /// ありがとうの一覧（今日・過去）の操作。メッセージを添えるシートを出していれば、シートの操作
    private func thanksTargetListActions(_ list: ThanksTargetListViewModel<some Any>) -> [AvailableAction] {
        if let thanks = list.thanks {
            return thanksActions(thanks) {
                // iOSでは閉じ始めた後、閉じきると`onDismiss`が届くので、続けて送る
                list.send(.thanksDismissed)
                list.send(.thanksDisappeared)
            }
        }
        let state = list.state
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    list.send(.errorDismissed)
                },
            ]
        }
        if state.isSelecting {
            return thanksTargetSelectingActions(list)
        }
        let selection = list.selection
        var actions = [AvailableAction]()
        if list.summary.thankableItems.contains(where: selection.isSelectable) {
            actions += [
                AvailableAction(
                    "sendThanks",
                    summary: "ハートを押す（ありがとうだけを伝える。まだ送っていない家事だけ）",
                    arguments: ["id"]
                ) { arguments in
                    list.send(.heartTapped(itemId: arguments["id", default: ""]))
                },
            ]
        }
        if !list.summary.thankableItems.isEmpty {
            actions.append(AvailableAction(
                "openThanks",
                summary: "家事の行を押す（メッセージを添えるシートを出す）",
                arguments: ["id"]
            ) { arguments in
                list.send(.rowTapped(itemId: arguments["id", default: ""]))
            })
        }
        if selection.hasSelectableItems {
            actions.append(AvailableAction("startSelecting", summary: "「選択」を押す（複数選択モードに入る）") { _ in
                list.send(.selectingChanged(true))
            })
        }
        return actions
    }

    /// 複数選択モードの操作
    func thanksTargetSelectingActions(_ list: ThanksTargetListViewModel<some Any>) -> [AvailableAction] {
        let state = list.state
        var actions = [
            AvailableAction(
                "select",
                summary: "家事を選ぶ（まだありがとうを送っていない家事だけ選べる）",
                arguments: ["id"]
            ) { arguments in
                list.send(.selectionChanged(state.selectedIDs.union([arguments["id", default: ""]])))
            },
        ]
        if !state.selectedIDs.isEmpty {
            actions.append(AvailableAction("deselect", summary: "選んだ家事を外す", arguments: ["id"]) { arguments in
                list.send(.selectionChanged(state.selectedIDs.subtracting([arguments["id", default: ""]])))
            })
        }
        if !list.selection.targets.isEmpty {
            actions.append(AvailableAction("sendBulkThanks", summary: "選んだ家事へまとめてありがとうを送る") { _ in
                list.send(.bulkThanksTapped)
            })
        }
        actions.append(AvailableAction("stopSelecting", summary: "選択をやめるボタンを押す") { _ in
            list.send(.selectingChanged(false))
        })
        return actions
    }

    /// メッセージを添えるシートの操作
    ///
    /// 送っている途中は全画面の通信中の表示で、何も操作できない
    /// - Parameter dismiss: シートを下へスワイプして閉じたことを、シートを出している親へ伝える
    func thanksActions(
        _ thanks: HouseworkThanksViewModel,
        dismiss: @escaping @MainActor () -> Void
    ) -> [AvailableAction] {
        let state = thanks.state
        if state.isSending {
            return []
        }
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    thanks.send(.errorDismissed)
                },
            ]
        }
        var actions = [
            AvailableAction("inputMessage", summary: "メッセージを入力する（入力欄を置き換える）", arguments: ["message"]) { arguments in
                thanks.send(.messageChanged(arguments["message", default: ""]))
            },
        ]
        if state.draft.canSubmit {
            actions.append(AvailableAction("send", summary: "ハートのボタンを押す（メッセージを添えて送る）") { _ in
                thanks.send(.sendTapped)
            })
        }
        actions.append(AvailableAction("dismiss", summary: "シートを下へスワイプして閉じる") { _ in
            dismiss()
        })
        return actions
    }

    /// メッセージを添えるシートが閉じきったことを伝える
    ///
    /// iOSではシートが閉じきると`onDismiss`が届く。シートの中で送って閉じたときは、送り終わるまで閉じないので、
    /// 非同期の処理を待った後に、閉じきったことにする
    private func thanksSheetDisappearedIfNeeded(_ list: ThanksTargetListViewModel<some Any>) {
        guard list.thanks == nil, list.state.hasPendingThanksFeedback else { return }
        list.send(.thanksDisappeared)
    }

}

@MainActor
public extension AgentSession.Root {

    /// ありがとうを伝えられる家事の一覧（今日・過去）。開く元の代役は置かない
    /// - Parameter openPastList: 今日の一覧の「昨日までの家事を見る」で、過去の一覧をpushする処理。
    ///   一覧を一番下に出すとき（開く元の画面が無いとき）は`nil`で、押す操作を並べない
    static func thanksTargetList(
        _ list: AgentSession.ThanksTargetListRoot,
        calendar: Calendar,
        openPastList: (@MainActor () -> Void)? = nil
    ) -> Self {
        Self(
            screen: { $0.thanksTargetListScreen(list) },
            snapshot: { introspector, _ in introspector.thanksTargetListSnapshot(list, calendar: calendar) },
            actions: { introspector in
                let actions = introspector.thanksTargetListActions(list)
                // 「昨日までの家事を見る」は今日の一覧だけにあり、戻るボタンを押せるときと同じく、シート・アラート・複数選択モードの間は押せない
                guard let openPastList, case .today = list, list.canGoBack else { return actions }
                return actions + [
                    AppIntrospector.AvailableAction(
                        "openPastList",
                        summary: "「昨日までの家事を見る」を押す（過去のありがとう漏れの一覧を開く）"
                    ) { _ in
                        openPastList()
                    },
                ]
            },
            didSettle: { $0.thanksSheetDisappearedIfNeeded(list) },
            canGoBack: { _ in list.canGoBack },
            coversTabBar: { _ in list.coversTabBar }
        )
    }

}

extension AgentSession.ThanksTargetListRoot {

    /// メッセージを添えるシート・エラーのアラートを出しているか（複数選択モードでもタブバーは出たまま）
    @MainActor
    var coversTabBar: Bool {
        switch self {
        case let .today(list):
            list.thanks != nil || list.state.error != nil

        case let .past(list):
            list.thanks != nil || list.state.error != nil
        }
    }

    /// pushで開いたとき、戻るボタンを押せるか。メッセージを添えるシート・エラーのアラートを出している間と、
    /// 複数選択モードの間（iOSは戻るボタンを隠す）は押せない
    @MainActor
    var canGoBack: Bool {
        switch self {
        case let .today(list):
            list.thanks == nil && list.state.error == nil && !list.state.isSelecting

        case let .past(list):
            list.thanks == nil && list.state.error == nil && !list.state.isSelecting
        }
    }

}
