//
//  HouseworkBoardViewModel+Types.swift
//  LocalPackage
//

import Foundation
import HometeDomain

public extension HouseworkBoardViewModel {

    /// ボードを組み立て、書き込むのに使う、画面の外から決まる値
    struct Context: Equatable, Sendable {

        public var now: Date
        /// 操作している本人
        public var account: Account
        public var members: CohabitantMemberList
        /// 日付ごとのテンプレートの家事。未登録のテンプレートの家事もボードに並ぶ
        public var templateContext: HouseworkTemplateContext
        /// 遡って選べる日数を決める保存期間
        public var storagePolicy: HouseworkStoragePolicy
        /// テンプレートを読み込んでいる途中か。通知・App Intentから完了シートを開く家事を探すのを待つのに使う
        public var isTemplateLoading: Bool

        public init(
            now: Date,
            account: Account,
            members: CohabitantMemberList,
            templateContext: HouseworkTemplateContext,
            storagePolicy: HouseworkStoragePolicy,
            isTemplateLoading: Bool
        ) {
            self.now = now
            self.account = account
            self.members = members
            self.templateContext = templateContext
            self.storagePolicy = storagePolicy
            self.isTemplateLoading = isTemplateLoading
        }

    }

    /// 中身のViewModelをまだ持たない、ボードから出すシート
    enum Sheet: Equatable, Sendable {

        /// 家事の登録
        case register
        /// ありがとうのメッセージを書く
        case thanks(HouseworkBoardItem)
        /// 手伝った人を足す
        case addHelper(HouseworkBoardItem)
        /// 年月ラベルから開く、日付を選ぶカレンダー
        case datePicker

        /// 閉じきったことを伝えるときの種類
        public var kind: SheetKind {
            switch self {
            case .register: .register
            case .thanks: .thanks
            case .addHelper: .addHelper
            case .datePicker: .datePicker
            }
        }

    }

    /// シートの種類
    enum SheetKind: Equatable, Sendable {

        case register
        case thanks
        case addHelper
        case datePicker

    }

    /// ボードの上に全画面で出す画面
    enum FullScreen: Equatable, Sendable {

        /// 家事テンプレート
        case houseworkTemplate
        /// ペイウォール。どこから開いたか（Analytics）を持つ
        case paywall(PaywallAnalyticsStep)

    }

    /// まとめて完了にできた家事。ほめっとがほめるのに使う
    struct BulkCompletion: Equatable, Sendable {

        public var completedCount: Int
        /// 完了にした家事のポイントの合計
        public var point: Int

        public init(completedCount: Int, point: Int) {
            self.completedCount = completedCount
            self.point = point
        }

    }

    struct State: Equatable, Sendable {

        /// 日付の一覧と選んでいる日
        public var dateList: HouseworkDateList
        /// 表示しているタブ（未完了・完了の確認待ち・完了）
        public var selectedState: HouseworkState
        /// 複数選択のモードか
        public var isSelecting: Bool
        /// 複数選択で選んでいる家事のID
        public var selectedIds: Set<String>
        /// pushで開いている家事詳細（積んだ順）
        public var detailPath: [HouseworkBoardItem]
        /// 出しているシート。完了にするシートは`HouseworkBoardViewModel.completion`
        public var sheet: Sheet?
        /// 出している全画面の画面
        public var fullScreen: FullScreen?
        /// カレンダーの「上限を増やす」を押した。カレンダーが閉じきってからペイウォールを出す
        public var hasPendingDatePickerPaywall: Bool
        /// ありがとうのシートで初めてありがとうを伝えた。シートが閉じきってから演出を出す
        public var hasPendingThanksFeedback: Bool
        /// 初めてありがとうを伝えた回数。増えるたびにありがとうの演出を出す
        public var thanksFeedbackCount: Int
        /// 最後にまとめて完了にできた家事
        public var lastBulkCompletion: BulkCompletion?
        /// まとめて完了にできた回数。増えるたびにほめっとがほめる
        public var bulkCompletionCount: Int
        /// 「再読み込み」で家事の購読を張り直している途中か
        public var isReloading: Bool
        /// 書き込みで起きたエラー
        public var error: DomainError?

        public init(
            dateList: HouseworkDateList,
            selectedState: HouseworkState = .incomplete,
            isSelecting: Bool = false,
            selectedIds: Set<String> = [],
            detailPath: [HouseworkBoardItem] = [],
            sheet: Sheet? = nil,
            fullScreen: FullScreen? = nil,
            hasPendingDatePickerPaywall: Bool = false,
            hasPendingThanksFeedback: Bool = false,
            thanksFeedbackCount: Int = 0,
            lastBulkCompletion: BulkCompletion? = nil,
            bulkCompletionCount: Int = 0,
            isReloading: Bool = false,
            error: DomainError? = nil
        ) {
            self.dateList = dateList
            self.selectedState = selectedState
            self.isSelecting = isSelecting
            self.selectedIds = selectedIds
            self.detailPath = detailPath
            self.sheet = sheet
            self.fullScreen = fullScreen
            self.hasPendingDatePickerPaywall = hasPendingDatePickerPaywall
            self.hasPendingThanksFeedback = hasPendingThanksFeedback
            self.thanksFeedbackCount = thanksFeedbackCount
            self.lastBulkCompletion = lastBulkCompletion
            self.bulkCompletionCount = bulkCompletionCount
            self.isReloading = isReloading
            self.error = error
        }

    }

    enum Action: Equatable, Sendable {

        /// 画面を出した。家事とメンバーの購読を始める
        case appeared
        /// 日付・アカウント・メンバー・テンプレート・保存期間が変わった
        case contextChanged(Context)
        /// 日付の一覧で日を選んだ
        case dateSelected(Date)
        /// タブを切り替えた
        case stateSelected(HouseworkState)
        /// 複数選択のモードに入った・抜けた
        case selectingChanged(Bool)
        /// 複数選択で選ぶ家事を変えた
        case selectionChanged(Set<String>)
        /// 一括操作のボタンを押した
        case bulkActionTapped(HouseworkQuickAction)
        /// 家事の行を押した（詳細を開く）
        case itemTapped(id: String)
        /// 戻るなどで、pushで開いている詳細が変わった
        case detailPathChanged([HouseworkBoardItem])
        /// 家事の行の「完了にする」を押した
        case completeTapped(id: String)
        /// 家事の行のハートを押した（メッセージを書かずにありがとうを伝える）
        case thanksTapped(id: String)
        /// 家事の行のメニューで操作を選んだ
        case menuActionSelected(HouseworkQuickAction, id: String)
        /// 完了にするシートを下へスワイプして閉じた
        case completionDismissed
        /// お願いする人を選ぶシートを下へスワイプして閉じた
        case requestDismissed
        /// 追加ボタンを押した
        case addTapped
        /// 年月ラベルを押した（カレンダーを開く）
        case yearMonthTapped
        /// カレンダーで日を選んだ
        case datePickerDateSelected(Date)
        /// カレンダーの「上限を増やす」を押した
        case datePickerStorageLimitTapped
        /// 日付の一覧の「上限を増やす」を押した
        case storageLimitTapped
        /// テンプレートのボタンを押した
        case houseworkTemplateTapped
        /// ありがとうのシートで、初めてありがとうを伝えた
        case thanksFirstSent
        /// シートを閉じた（閉じるボタン・スワイプ）
        case sheetDismissed
        /// シートが閉じきった
        case sheetDisappeared(SheetKind)
        /// 全画面の画面を閉じた
        case fullScreenDismissed
        /// 家事の読み込みに失敗した画面で「再読み込み」を押した
        case retryTapped
        /// エラーのアラートを閉じた
        case errorDismissed
        /// 通知・App Intentから開く画面が届いた、または開ける状態になったかもしれない
        case pendingRouteChanged

    }

}

extension HouseworkBoardViewModel {

    enum Message {

        case action(Action)
        /// 家事の一覧が変わった
        case storedItemsChanged
        /// 「再読み込み」で家事の購読を張り直し終えた
        case reloadFinished
        /// ハートのありがとうが終わった。初めてのありがとうだったかを持つ
        case thanksFinished(Result<Bool, any Error>)
        /// 一括操作が終わった。初めてのありがとうを含むかを持つ
        case bulkFinished(HouseworkQuickAction, targets: [HouseworkBoardItem], Result<Bool, any Error>)

    }

}

/// 家事ボードが始める、家事とメンバーの購読
///
/// iOSでは`HouseworkManager`・`CohabitantStore`の購読で、ダッシュボードと共有している。
/// CLI・行動テストは購読しないので、何もしない処理を渡す
public struct HouseworkBoardSubscription: Sendable {

    public typealias Context = HouseworkBoardViewModel.Context

    /// 家事とメンバーの購読を始める（購読中なら何もしない）。購読する期間は、呼んだときの`Context`で決める
    public let start: @MainActor @Sendable (Context) async -> Void
    /// 失敗した家事の購読を張り直す
    public let restart: @MainActor @Sendable (Context) async -> Void
    /// 選んだ日の家事も届くように、購読する期間を寄せる
    public let focus: @MainActor @Sendable (Date) async -> Void

    public init(
        start: @escaping @MainActor @Sendable (Context) async -> Void,
        restart: @escaping @MainActor @Sendable (Context) async -> Void,
        focus: @escaping @MainActor @Sendable (Date) async -> Void
    ) {
        self.start = start
        self.restart = restart
        self.focus = focus
    }

}
