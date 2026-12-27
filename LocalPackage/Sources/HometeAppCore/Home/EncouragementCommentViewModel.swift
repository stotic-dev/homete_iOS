//
//  EncouragementCommentViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// ダッシュボードの励ましのカード
///
/// 上の段にはあなたへのお願い・感謝の促し・過去の促し・ねぎらいのうち1つを出す（`DashboardLeadMessage`）。
/// 過去の促しは、ホームが出るたびに1回と数えて1日に2回まで出す。
/// 届いたありがとうは下の段に、同じ数え方で1日に3回まで出し、×で閉じたらその日は出さない。
/// 感謝の促しと届いたありがとうはその場で計算するため、ありがとうが届いたり送ったりすればすぐに件数が変わる。
/// ねぎらいのコメントは、家事やメンバーが変わるたびにStoreへ最新の状況を渡して決め直させる。
/// ありがとうの一覧へのpushは、ナビゲーションのパスを持つViewが行う
@MainActor
@Observable
public final class EncouragementCommentViewModel {

    /// カードの表示に使う、画面の外から決まる値
    public struct Context: Equatable, Sendable {

        public var now: Date
        /// 今日の曜日・日付に当てはまる家事テンプレート。今日の家事の件数に未登録分を数えるのに使う
        public var template: HouseworkTemplateDay?
        public var members: CohabitantMemberList
        /// 操作している本人
        public var account: Account

        public init(now: Date, template: HouseworkTemplateDay?, members: CohabitantMemberList, account: Account) {
            self.now = now
            self.template = template
            self.members = members
            self.account = account
        }

    }

    public enum Action: Equatable, Sendable {

        /// 日付・テンプレート・メンバー・アカウントが変わった
        case contextChanged(Context)
        /// ホームが出た（タブの切り替え・push先からの戻りを含む）
        case appeared
        /// ホームが隠れた（別のタブ・pushした先へ移った）。隠れている間は、出した回として数えず、分析イベントも送らない
        case disappeared
        /// アプリがバックグラウンドに入った
        case enteredBackground
        /// アプリが前面に戻った。権限などのOSのダイアログを閉じたときにも届く
        case becameActive
        /// カードに出すもの（`displayTrigger`）が変わった
        case displayChanged
        /// ありがとうの促しの「ありがとうを伝える」を押した
        case thanksTapped
        /// 過去の促しのボタンを押した
        case pastThanksTapped
        /// 届いたありがとうの×を押した
        case receivedThanksDismissed
        /// ねぎらいのコメントを評価した
        case commentRated(EncouragementCommentAnalyticsRating)

    }

    /// ねぎらいのコメントを決め直すきっかけになる値
    public struct CommentUpdateTrigger: Equatable, Sendable {

        /// 家事が1件もないグループでは、初回の取得が終わっても`items`が空のまま変わらないため、読み込み状態も見る
        let loadState: ListenerLoadState
        let items: StoredAllHouseworkList
        let members: CohabitantMemberList
        let todayTotalCount: Int
        let day: Date

    }

    /// カードに出すもの。変わったら`Action.displayChanged`を送り、出した回数を数える・分析イベントを送る
    public struct DisplayTrigger: Equatable, Sendable {

        let isReceivedThanksShown: Bool
        let isPastThanksPromptShown: Bool
        let shownKinds: [EncouragementCommentAnalyticsKind]

    }

    public private(set) var context: Context
    /// 届いたありがとうを出した記録。端末に保存し、1日に出す回数の上限と×で隠した状態を覚えておく
    public internal(set) var receivedThanksRecord: ReceivedThanksDisplayRecord
    /// 過去の促しを出した記録。端末に保存し、1日に出す回数の上限を覚えておく
    public internal(set) var pastThanksPromptRecord: PastThanksPromptDisplayRecord
    /// ホームが出た回の通し番号。タブの切り替え・push先からの戻り・アプリへの復帰で進める
    public private(set) var appearance = 0
    /// 届いたありがとうを出した回として数えた、ホームが出た回の通し番号。表示中に上限に達しても消さないために使う
    var receivedThanksCountedAppearance: Int?
    /// 過去の促しを出した回として数えた、ホームが出た回の通し番号。表示中に上限に達しても消さないために使う
    var pastThanksPromptCountedAppearance: Int?
    /// カードを画面に出しているか。出していない間に表示が変わっても、数えたり分析イベントを送ったりしない
    @ObservationIgnored var isVisible = false
    /// アプリがバックグラウンドに入ったか。復帰したときだけホームが出た回として数えるために使う
    @ObservationIgnored private var hasEnteredBackground = false
    /// 最後に「出した」と分析イベントを送ったコメントの種類
    @ObservationIgnored var loggedShownKinds: [EncouragementCommentAnalyticsKind] = []
    /// 今のホームの表示で、まだ「出した」と分析イベントを送っていないか。ホームが出るたびに送り直す
    @ObservationIgnored var needsLogShownKinds = true

    @ObservationIgnored let houseworkListStore: HouseworkListStore
    @ObservationIgnored private let encouragementCommentStore: EncouragementCommentStore
    @ObservationIgnored let displayRecordClient: EncouragementDisplayRecordClient
    @ObservationIgnored let analyticsClient: AnalyticsClient
    @ObservationIgnored let calendar: Calendar

    public init(
        context: Context,
        houseworkListStore: HouseworkListStore,
        encouragementCommentStore: EncouragementCommentStore,
        displayRecordClient: EncouragementDisplayRecordClient,
        analyticsClient: AnalyticsClient,
        calendar: Calendar
    ) {
        self.context = context
        self.houseworkListStore = houseworkListStore
        self.encouragementCommentStore = encouragementCommentStore
        self.displayRecordClient = displayRecordClient
        self.analyticsClient = analyticsClient
        self.calendar = calendar
        receivedThanksRecord = displayRecordClient.loadReceivedThanks()
        pastThanksPromptRecord = displayRecordClient.loadPastThanksPrompt()
    }

    /// カードの先頭に出すもの
    public var leadMessage: DashboardLeadMessage {
        .select(
            receivedRequest: receivedRequest,
            thanksPrompt: thanksPrompt,
            pastThanksPrompt: pastThanksPrompt,
            canShowPastThanksPrompt: pastThanksPromptRecord
                .reconciled(now: context.now, calendar: calendar)
                .canShow(isCountedInCurrentAppearance: pastThanksPromptCountedAppearance == appearance)
        )
    }

    /// ねぎらいのコメント。生成を待っている間は`nil`
    public var comment: EncouragementComment? {
        encouragementCommentStore.comment
    }

    /// 出している、届いたありがとう。出さなければ`nil`
    public var shownReceivedThanks: ReceivedThanksSummary? {
        let receivedThanks = receivedThanks
        return isReceivedThanksShown(receivedThanks) ? receivedThanks : nil
    }

    public var commentUpdateTrigger: CommentUpdateTrigger {
        .init(
            loadState: houseworkListStore.loadState,
            items: houseworkListStore.items,
            members: context.members,
            todayTotalCount: todayTotalCount,
            day: calendar.startOfDay(for: context.now)
        )
    }

    public var displayTrigger: DisplayTrigger {
        let isReceivedThanksShown = isReceivedThanksShown(receivedThanks)
        let leadMessage = leadMessage
        return .init(
            isReceivedThanksShown: isReceivedThanksShown,
            isPastThanksPromptShown: leadMessage.isPastThanksPrompt,
            shownKinds: shownKinds(leadMessage: leadMessage, isReceivedThanksShown: isReceivedThanksShown)
        )
    }

    public func send(_ action: Action) {
        switch action {
        case let .contextChanged(context):
            self.context = context
            applyDisplay()

        case .appeared:
            isVisible = true
            appearance += 1
            // ホームが出るたびに、出しているコメントの種類を送り直す
            needsLogShownKinds = true
            applyDisplay()

        case .disappeared:
            isVisible = false

        case .enteredBackground:
            hasEnteredBackground = true

        case .becameActive:
            // 権限やトラッキング同意のOSのダイアログを閉じたときも届くが、ホームは出たままなので数えない
            guard hasEnteredBackground else { return }
            hasEnteredBackground = false
            appearance += 1
            applyDisplay()

        case .displayChanged:
            applyDisplay()

        case .thanksTapped, .pastThanksTapped, .receivedThanksDismissed, .commentRated:
            handleCardAction(action)
        }
    }

    /// 最新の家事の実施状況で、ねぎらいのコメントを決め直す
    ///
    /// `commentUpdateTrigger`が変わるたびに、Viewのタスクから呼ぶ。生成はStoreがViewのタスクから切り離して走らせるので、
    /// 途中でタスクがキャンセルされても生成と保存は最後まで行われる。
    /// キャンセルされたとき（ホームから離れた・決め直しが始まった）は、生成を終えても出した回として数えず、分析イベントも送らない
    public func updateComment() async {
        await encouragementCommentStore.update(
            ownUserId: context.account.id,
            members: context.members,
            todayTotalCount: todayTotalCount,
            now: context.now,
            calendar: calendar
        )
        guard !Task.isCancelled else { return }
        applyDisplay()
    }

}
