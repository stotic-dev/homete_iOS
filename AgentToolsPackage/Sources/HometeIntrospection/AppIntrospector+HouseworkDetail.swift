//
//  AppIntrospector+HouseworkDetail.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 家事詳細と、そこから開くシートの状態・操作
///
/// ここではActionへ渡すだけにし、判断は`HouseworkDetailViewModel`に任せる。
extension AppIntrospector {

    static let houseworkDetailActionNames: Set<String> = Set(SnapshotName.detailActions.map(\.name))
        .union([
            "openDetail", "back", "editMemo", "toggleMemoItem", "selectPostponeDate", "confirmPostpone",
            "cancelPostpone", "closeMemoAlert", "selectMember",
        ])
        .union(houseworkDetailImageActionNames)

    func houseworkDetailSnapshot(
        _ host: any HouseworkDetailHosting,
        availableActions: [ActionDescriptor]
    ) -> AppSnapshot {
        let detail = host.detail
        return AppSnapshot(
            currentScreen: houseworkDetailScreen(host),
            availableActions: availableActions,
            houseworkComplete: detail?.completion.map(HouseworkCompleteSnapshot.init),
            houseworkMemoEdit: detail?.memoEdit.map(HouseworkMemoEditSnapshot.init),
            houseworkDetailHost: HouseworkDetailHostSnapshot(host),
            houseworkDetail: detail.map { HouseworkDetailSnapshot($0, host: host) },
            houseworkAddHelper: detail?.addHelper.map(HouseworkAddHelperSnapshot.init),
            houseworkRequest: detail?.request.map(HouseworkRequestSnapshot.init),
            houseworkThanks: detail?.thanks.map(HouseworkThanksSnapshot.init)
        )
    }

    func houseworkDetailScreen(_ host: any HouseworkDetailHosting) -> ScreenName {
        guard let detail = host.detail else { return .houseworkDetailHost }
        if detail.completion != nil {
            return .houseworkComplete
        }
        if detail.thanks != nil {
            return .houseworkThanks
        }
        if detail.memoEdit != nil {
            return .houseworkMemoEdit
        }
        if detail.addHelper != nil {
            return .houseworkAddHelper
        }
        if detail.request != nil {
            return .houseworkRequest
        }
        switch detail.state.presentedSheet {
        case .postponeDatePicker:
            return .houseworkPostponeDatePicker

        case nil:
            return houseworkDetailImageScreen(detail.image) ?? .houseworkDetail
        }
    }

    /// 家事詳細の上に、タブバーまで覆うもの（シート・全画面・アラート・通信中の表示）を出しているか。
    /// `houseworkDetailActions`が詳細画面の操作の代わりに並べるものと同じ
    func houseworkDetailCoversTabBar(_ host: any HouseworkDetailHosting) -> Bool {
        guard let detail = host.detail else { return false }
        let state = detail.state
        return detail.completion != nil || detail.thanks != nil || detail.memoEdit != nil || detail.addHelper != nil
            || detail.request != nil
            || state.presentedSheet != nil || detail.image.state.isUploading
            || houseworkDetailImageModalActions(detail.image, host: host) != nil
            || state.isProcessing || state.postponeConfirmation != nil || state.isPresentedMemoNotEditableAlert
            || state.error != nil
    }

    func houseworkDetailActions(_ host: any HouseworkDetailHosting) -> [AvailableAction] {
        guard let detail = host.detail else {
            return [
                AvailableAction("openDetail", summary: "家事を押す（家事詳細を開く）") { _ in
                    host.openDetail()
                },
            ]
        }
        if let completion = detail.completion {
            return completionActions(completion) { detail.send(.completionDismissed) }
        }
        if let thanks = detail.thanks {
            // iOSではシートを閉じ始めた後、閉じきると`onDismiss`が届くので、続けて送る
            return thanksActions(thanks) {
                detail.send(.thanksDismissed)
                detail.send(.thanksDisappeared)
            }
        }
        if let memoEdit = detail.memoEdit {
            return memoEditActions(memoEdit) { detail.send(.memoEditDismissed) }
        }
        if let addHelper = detail.addHelper {
            return addHelperActions(addHelper) { detail.send(.addHelperDismissed) }
        }
        if let request = detail.request {
            return requestActions(request) { detail.send(.requestDismissed) }
        }
        if let sheet = detail.state.presentedSheet {
            return detailSheetActions(sheet, detail: detail, host: host)
        }
        let state = detail.state
        // 画像を上げている途中は、詳細画面と同じ全画面の通信中の表示で操作できない
        if detail.image.state.isUploading {
            return []
        }
        if let imageModalActions = houseworkDetailImageModalActions(detail.image, host: host) {
            return imageModalActions
        }
        if state.isProcessing || state.postponeConfirmation != nil || state.isPresentedMemoNotEditableAlert
            || state.error != nil {
            return detailModalActions(detail)
        }
        return detailScreenActions(detail, host: host)
    }

}

private extension AppIntrospector {

    /// カレンダーのシートの操作
    ///
    /// iOSではシートを閉じ始めた後、閉じきると`sheetDisappeared`が届くので、続けて送る
    func detailSheetActions(
        _ sheet: HouseworkDetailViewModel.Sheet,
        detail: HouseworkDetailViewModel,
        host: any HouseworkDetailHosting
    ) -> [AvailableAction] {
        let dismiss = AvailableAction("dismiss", summary: "シートを下へスワイプして閉じる") { _ in
            detail.send(.sheetDismissed)
            detail.send(.sheetDisappeared(sheet))
        }
        return [
            AvailableAction(
                "selectPostponeDate",
                summary: "まわす日を選ぶ（yyyy-MM-dd。カレンダーが閉じきってからまわす）",
                arguments: ["date"]
            ) { arguments throws(IntrospectionError) in
                let date = try Self.postponeDate(arguments, host: host)
                detail.send(.postponeDateSelected(date))
                detail.send(.sheetDisappeared(.postponeDatePicker))
            },
            AvailableAction("close", summary: "閉じるボタンを押す") { _ in
                detail.send(.sheetDismissed)
                detail.send(.sheetDisappeared(.postponeDatePicker))
            },
            dismiss,
        ]
    }

    /// 全画面の通信中の表示・アラートを出している間の操作。通信中は何も操作できない
    func detailModalActions(_ detail: HouseworkDetailViewModel) -> [AvailableAction] {
        let state = detail.state
        if state.isProcessing {
            return []
        }
        if let confirmation = state.postponeConfirmation {
            return [
                AvailableAction("confirmPostpone", summary: "確認のアラートで「まわす」「まとめる」を押す") { _ in
                    detail.send(.postponeConfirmed(confirmation))
                },
                AvailableAction("cancelPostpone", summary: "確認のアラートで「キャンセル」を押す") { _ in
                    detail.send(.postponeConfirmationDismissed)
                },
            ]
        }
        if state.isPresentedMemoNotEditableAlert {
            return [
                AvailableAction("closeMemoAlert", summary: "メモを保存できなかったことを伝えるアラートを閉じる") { _ in
                    detail.send(.memoNotEditableAlertDismissed)
                },
            ]
        }
        return [
            AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                detail.send(.errorDismissed)
            },
        ]
    }

    /// 家事詳細の画面の操作
    func detailScreenActions(
        _ detail: HouseworkDetailViewModel,
        host: any HouseworkDetailHosting
    ) -> [AvailableAction] {
        let item = detail.state.item.originalItem
        var actions = detail.actions.map { action in
            AvailableAction(SnapshotName.detailAction(action), summary: Self.summary(of: action)) { _ in
                detail.send(.actionTapped(action))
            }
        }
        if item.canEditMemo {
            actions.append(AvailableAction("editMemo", summary: "メモの「編集」を押す（メモの編集シートを出す）") { _ in
                detail.send(.editMemoTapped)
            })
            let itemIds = Set(item.memo?.checklist.map(\.id) ?? [])
            if !itemIds.isEmpty, !detail.state.isSavingMemoCheck {
                actions.append(AvailableAction(
                    "toggleMemoItem",
                    summary: "メモのチェックリストの項目のチェックを切り替える",
                    arguments: ["id"]
                ) { arguments throws(IntrospectionError) in
                    let id = try Self.checklistItemId(arguments, in: itemIds)
                    detail.send(.memoChecklistItemToggled(id))
                })
            }
        }
        actions += houseworkDetailImageActions(detail.image)
        actions.append(AvailableAction("back", summary: "戻るボタンを押す（家事詳細を閉じる）") { _ in
            host.closeDetail()
        })
        return actions
    }

    // アクションごとに文言を返すだけの分岐で、アクションの数だけ増える
    // swiftlint:disable:next cyclomatic_complexity
    static func summary(of action: HouseworkDetailAction) -> String {
        switch action {
        case .complete:
            "「完了にする」を押す（完了にするシートを出す）"

        case .sendThanks:
            "「ありがとうを伝える」を押す（ありがとうを伝えるシートを出す）"

        case .addThanksMessage:
            "「メッセージを添える」を押す（ありがとうを伝えるシートを出す）"

        case .editThanksMessage:
            "「送ったメッセージを編集」を押す（ありがとうを伝えるシートを出す）"

        case .addHelper:
            "「手伝った人を追加」を押す（手伝った人を足すシートを出す）"

        case .request:
            "「お願いする…」を押す（お願いする人を選ぶシートを出す）"

        case .reassignRequest:
            "「ほかの人にお願いする…」を押す（お願いする人を選ぶシートを出す）"

        case .withdrawRequest:
            "「お願いを取り下げる」を押す"

        case .redo:
            "「もう一度やった」を押す"

        case .returnToIncomplete:
            "「未完了に戻す」を押す"

        case .postpone:
            "「別の日にまわす…」を押す（まわす日を選ぶカレンダーを出す）"

        case .remove:
            "「やらない」を押す"
        }
    }

    /// iOSのカレンダーで選べる日だけを受け付ける
    static func postponeDate(
        _ arguments: [String: String],
        host: any HouseworkDetailHosting
    ) throws(IntrospectionError) -> Date {
        let name = arguments["date", default: ""]
        guard let date = SnapshotName.day(named: name, calendar: host.calendar) else {
            throw IntrospectionError(
                code: .invalidArguments,
                message: "date \(name) は yyyy-MM-dd の形の、実在する日で指定してください"
            )
        }
        guard let range = host.postponeDateRange,
              range.canPostpone(to: date, calendar: host.calendar) else {
            throw IntrospectionError(
                code: .invalidArguments,
                message: "date \(name) はカレンダーで選べません（houseworkDetail.postponeDateRange の範囲で、今の日以外）"
            )
        }
        return date
    }

}

@MainActor
public extension AgentSession.Root {

    /// 家事詳細を開く元の画面
    static func houseworkDetail(_ host: any HouseworkDetailHosting) -> Self {
        Self(
            screen: { $0.houseworkDetailScreen(host) },
            snapshot: { $0.houseworkDetailSnapshot(host, availableActions: $1) },
            actions: { $0.houseworkDetailActions(host) },
            didSettle: { _ in thanksSheetDisappearedIfNeeded(host.detail) },
            coversTabBar: { $0.houseworkDetailCoversTabBar(host) }
        )
    }

    /// ありがとうを伝えるシートが閉じきったことを伝える
    ///
    /// iOSではシートが閉じきると`onDismiss`が届く。シートの中で送って閉じたときは、送り終わるまで閉じないので、
    /// 非同期の処理を待った後に、閉じきったことにする
    private static func thanksSheetDisappearedIfNeeded(_ detail: HouseworkDetailViewModel?) {
        guard let detail, detail.thanks == nil, detail.state.hasPendingThanksFeedback else { return }
        detail.send(.thanksDisappeared)
    }

}
