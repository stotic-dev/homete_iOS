//
//  HouseworkDetailViewModel+Types.swift
//  LocalPackage
//

import Foundation
import HometeDomain

public extension HouseworkDetailViewModel {

    /// 画面の外から決まる値
    struct Context: Equatable, Sendable {

        /// 操作している本人
        public var account: Account
        public var members: CohabitantMemberList
        /// プレミアムプランを購読中か。メモの上限と、画像を添えられるかが変わる
        public var isPremium: Bool
        /// 家事を別の日へまわすときに、まわす先のテンプレートの家事を見るのに使う
        public var templateContext: HouseworkTemplateContext

        public init(
            account: Account,
            members: CohabitantMemberList,
            isPremium: Bool,
            templateContext: HouseworkTemplateContext
        ) {
            self.account = account
            self.members = members
            self.isPremium = isPremium
            self.templateContext = templateContext
        }

    }

    /// 中身のViewModelをまだ持たない、詳細から開くシート
    enum Sheet: Equatable, Sendable {

        /// まわす日を選ぶカレンダー
        case postponeDatePicker

    }

    struct State: Equatable, Sendable {

        /// 表示している家事。家事の一覧が変わったら最新の記録に合わせる
        public var item: HouseworkBoardItem
        /// 出しているシート（子のViewModelを持つ、完了にする・ありがとうを伝える・メモの編集・手伝った人を足す・お願いする人を選ぶシートを除く）
        public var presentedSheet: Sheet?
        /// カレンダーで選んだ、まわす先の日。カレンダーが閉じきるのを待ってからまわす
        public var pendingPostponeDate: Date?
        /// 別の日へまわす前に、確認のアラートで確かめている内容
        public var postponeConfirmation: HouseworkPostponeConfirmation?
        /// チェックの保存中か
        /// - Note: 保存がリスナーに反映される前に次のチェックを保存すると、古いメモを元に書いて先のチェックを消すため、1つずつ保存する
        public var isSavingMemoCheck: Bool
        /// やり直し・未完了に戻す・お願いの取り下げ・「やらない」・メモの保存・別の日へまわす処理の途中か
        public var isProcessing: Bool
        /// メモを保存できなかった（家事が完了・「やらない」になっていた）ことを伝えるアラートを出しているか
        public var isPresentedMemoNotEditableAlert: Bool
        /// 直前の操作が失敗した理由。閉じる操作（`.errorDismissed`）で消える
        public var error: DomainError?
        /// 初めてありがとうを伝えた回数。増えるたびにありがとうの演出を出す
        public var thanksFeedbackCount: Int
        /// シートで初めてありがとうを伝え、シートが閉じきるのを待って演出を出す
        public var hasPendingThanksFeedback: Bool

        public init(
            item: HouseworkBoardItem,
            presentedSheet: Sheet? = nil,
            pendingPostponeDate: Date? = nil,
            postponeConfirmation: HouseworkPostponeConfirmation? = nil,
            isSavingMemoCheck: Bool = false,
            isProcessing: Bool = false,
            isPresentedMemoNotEditableAlert: Bool = false,
            error: DomainError? = nil,
            thanksFeedbackCount: Int = 0,
            hasPendingThanksFeedback: Bool = false
        ) {
            self.item = item
            self.presentedSheet = presentedSheet
            self.pendingPostponeDate = pendingPostponeDate
            self.postponeConfirmation = postponeConfirmation
            self.isSavingMemoCheck = isSavingMemoCheck
            self.isProcessing = isProcessing
            self.isPresentedMemoNotEditableAlert = isPresentedMemoNotEditableAlert
            self.error = error
            self.thanksFeedbackCount = thanksFeedbackCount
            self.hasPendingThanksFeedback = hasPendingThanksFeedback
        }

    }

    enum Action: Equatable, Sendable {

        /// アカウント・メンバー・プラン・テンプレートが変わった
        case contextChanged(Context)
        /// ナビゲーションバー・メニューのアクションを押した
        case actionTapped(HouseworkDetailAction)
        /// カレンダーのシートを閉じ始めた（下へのスワイプ・シートの中の操作）
        case sheetDismissed
        /// カレンダーのシートが閉じきった
        case sheetDisappeared(Sheet)
        /// ありがとうを伝えるシートを下へスワイプして閉じた
        case thanksDismissed
        /// ありがとうを伝えるシートが閉じきった
        case thanksDisappeared
        /// カレンダーで、まわす先の日を選んだ
        case postponeDateSelected(Date)
        /// 確認のアラートで「まわす」「まとめる」を押した
        /// - Note: アラートが閉じたこと（`.postponeConfirmationDismissed`）と、どちらが先に届いてもまわせるよう、確かめた内容を受け取る
        case postponeConfirmed(HouseworkPostponeConfirmation)
        /// 確認のアラートを閉じた（了承・キャンセルのどちらでも）
        case postponeConfirmationDismissed
        /// 完了にするシートを下へスワイプして閉じた
        case completionDismissed
        /// 手伝った人を足すシートを下へスワイプして閉じた
        case addHelperDismissed
        /// お願いする人を選ぶシートを下へスワイプして閉じた
        case requestDismissed
        /// メモの「編集」を押した
        case editMemoTapped
        /// メモの編集シートを下へスワイプして閉じた
        case memoEditDismissed
        /// メモのチェックリストの項目のチェックを切り替えた
        case memoChecklistItemToggled(HouseworkMemoChecklistItem.ID)
        /// メモを保存できなかったことを伝えるアラートを閉じた
        case memoNotEditableAlertDismissed
        /// エラーの表示を閉じた
        case errorDismissed

    }

    /// 呼び出し側へ返す結果。返したら呼び出し側は詳細を閉じる
    enum Outcome: Equatable, Sendable {

        /// 「やらない」にした。一覧から取り下げた家事の詳細は見られても意味がない
        case removed
        /// 別の日へまわした。まわした家事はこの日の一覧から消える
        case postponed

    }

}

extension HouseworkDetailViewModel {

    enum Message {

        case action(Action)
        /// 家事の一覧が変わった
        case storedItemsChanged
        /// やり直し・未完了に戻す・お願いの取り下げ・「やらない」が終わった
        case commandFinished(HouseworkDetailAction, Result<Void, any Error>)
        case memoSaveFinished(Result<Void, any Error>)
        /// チェックの保存が終わった。失敗したら`target`（切り替える前の家事）を元に戻す
        case memoCheckSaveFinished(target: HouseworkBoardItem, Result<Void, any Error>)
        case postponeFinished(Result<HouseworkPostponeResult, any Error>)
        /// 完了にするシートを閉じた後に、完了の書き込みが失敗した
        case completionFailed(DomainError)

    }

}

// MARK: - 状態から求める値

public extension HouseworkDetailViewModel {

    /// この家事に対して行えるアクション（ナビゲーションバーとメニューに出す順番）
    var actions: [HouseworkDetailAction] {
        HouseworkDetailAction.actions(
            for: state.item,
            ownUserId: context.account.id,
            canAddHelper: state.item.canAddHelper(members: context.members),
            canRequest: !state.item.requestCandidates(members: context.members).isEmpty
        )
    }

    /// ナビゲーションバーに単独のボタンとして出すアクション
    var primaryAction: HouseworkDetailAction? {
        actions.first(where: \.isPrimary)
    }

    /// 「その他」のメニューに入れるアクション
    var menuActions: [HouseworkDetailAction] {
        actions.filter { !$0.isPrimary }
    }

}

extension HouseworkDetailViewModel {

    var memoLimitPolicy: HouseworkMemoLimitPolicy {
        .init(isPremium: context.isPremium)
    }

}
