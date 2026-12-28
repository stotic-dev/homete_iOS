//
//  AppIntrospector+IncompleteHouseworkList.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 今日の未完了の家事の一覧の状態・操作と、家事ボードと共通の行のクイックアクションの操作
///
/// ここではActionへ渡すだけにし、判断は`IncompleteHouseworkListViewModel`・`HouseworkQuickActionViewModel`に任せる。
extension AppIntrospector {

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
        let ids = Set(items.map(\.id))
        return [
            AvailableAction(
                "complete",
                summary: "家事の「完了にする」を押す（完了にするシートを出す）",
                arguments: ["id"]
            ) { arguments throws(IntrospectionError) in
                let id = arguments["id", default: ""]
                guard ids.contains(id) else {
                    throw IntrospectionError(code: .invalidArguments, message: "id \(id) の家事は一覧にありません")
                }
                list.send(.completeTapped(id: id))
            },
            menuAction(items: items, menuActions: list.menuActions(for:)) { action, id in
                list.send(.menuActionSelected(action, id: id))
            },
        ]
    }

    // MARK: - 行のクイックアクション（家事ボードと共通）

    // swiftlint:disable discouraged_optional_collection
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

}

@MainActor
public extension AgentSession.Root {

    /// 今日の未完了の家事の一覧（ダッシュボードの「もっと見る」からpushで開く）
    /// - Parameter openDetail: 家事の行を押して家事詳細をpushする処理。一覧を一番下に出すとき（開く元の画面が無いとき）は`nil`で、行を押す操作を並べない
    static func incompleteHouseworkList(
        _ list: IncompleteHouseworkListViewModel,
        calendar: Calendar,
        openDetail: (@MainActor (HouseworkBoardItem) -> Void)? = nil
    ) -> Self {
        Self(
            screen: { _ in list.completion == nil ? .incompleteHouseworkList : .houseworkComplete },
            snapshot: { $0.incompleteHouseworkListSnapshot(list, calendar: calendar, actions: $1) },
            actions: { introspector in
                let actions = introspector.incompleteHouseworkListActions(list)
                guard let openDetail,
                      list.completion == nil,
                      introspector.quickActionModalActions(list.quickActions) == nil else { return actions }
                return actions + AppIntrospector.openHouseworkDetailActions(
                    "openHouseworkDetail",
                    summary: "家事の行を押す（家事詳細を開く）",
                    items: list.summary.incompleteItems,
                    open: openDetail
                )
            },
            // 完了にするシート・まわす確認・エラーのアラートを出している間は戻れない
            canGoBack: { list.completion == nil && $0.quickActionModalActions(list.quickActions) == nil },
            coversTabBar: { list.completion != nil || $0.quickActionModalActions(list.quickActions) != nil }
        )
    }

}
