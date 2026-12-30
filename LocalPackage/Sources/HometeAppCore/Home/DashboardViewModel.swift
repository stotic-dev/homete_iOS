//
//  DashboardViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// グループに所属しているときのダッシュボードの状態と操作
///
/// iOSの`RegisteredContent`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// 「今日の家事」・貢献度のサマリーカード・「やり残している家事」は子のViewModelにし、
/// 画面の外から決まる値（`Context`）はこのViewModelから子へ渡す。
/// 今日の家事・やり残している家事の行のクイックアクション（まわす前の確認を含む）は、子のViewModel（`quickActions`）として1つだけ持つ。
/// 購読の状態（読み込み中・失敗）と、家事テンプレート・ペイウォールを出すかは、このViewModelを唯一の正にする。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集める。
@MainActor
@Observable
public final class DashboardViewModel {

    /// ダッシュボードの表示に使う、画面の外から決まる値
    public struct Context: Equatable, Sendable {

        public var now: Date
        /// 今日の曜日・日付に当てはまる家事テンプレート。無ければ`nil`
        public var template: HouseworkTemplateDay?
        /// 家事テンプレートを1件でも登録しているか。無ければテンプレートを勧めるバナーを出す
        public var hasTemplate: Bool
        public var members: CohabitantMemberList
        /// 操作している本人
        public var account: Account
        public var isPremium: Bool
        /// アプリ全体で広告を出すか（Remote Configの`ads_enabled`）
        public var isAdsEnabled: Bool
        /// 行のクイックアクションで別の日へまわすときに、まわす先のテンプレートの家事を見るのに使う
        public var templateContext: HouseworkTemplateContext

        public init(
            now: Date,
            template: HouseworkTemplateDay?,
            hasTemplate: Bool,
            members: CohabitantMemberList,
            account: Account,
            isPremium: Bool,
            isAdsEnabled: Bool,
            templateContext: HouseworkTemplateContext
        ) {
            self.now = now
            self.template = template
            self.hasTemplate = hasTemplate
            self.members = members
            self.account = account
            self.isPremium = isPremium
            self.isAdsEnabled = isAdsEnabled
            self.templateContext = templateContext
        }

    }

    public struct State: Equatable, Sendable {

        /// 購読のどれかが失敗したときのエラー。出している間は中身の代わりにエラーと「再読み込み」を出す
        public var loadFailure: DomainError?
        /// 購読の初回の読み込みを待っているか
        public var isLoading: Bool
        /// 家事テンプレートの画面を出しているか
        public var isShowingHouseworkTemplate: Bool
        /// 広告を消すためのペイウォールを出しているか
        public var isShowingPaywall: Bool

        public init(
            loadFailure: DomainError? = nil,
            isLoading: Bool = false,
            isShowingHouseworkTemplate: Bool = false,
            isShowingPaywall: Bool = false
        ) {
            self.loadFailure = loadFailure
            self.isLoading = isLoading
            self.isShowingHouseworkTemplate = isShowingHouseworkTemplate
            self.isShowingPaywall = isShowingPaywall
        }

    }

    public enum Action: Equatable, Sendable {

        /// 日付・テンプレート・メンバー・アカウント・プラン・広告の設定が変わった
        case contextChanged(Context)
        /// ダッシュボードが使う購読（貢献度・グループ・家事）のどれかの状態が変わった
        case loadStateChanged
        /// 読み込みに失敗したときの「再読み込み」を押した
        case retryTapped
        /// 広告の「広告を消す」を押した
        case removeAdsPromotionTapped
        /// ペイウォールを閉じた
        case paywallDismissed
        /// 家事テンプレートを勧めるバナーを押した
        case templateBannerTapped
        /// 家事テンプレートの画面を閉じた
        case houseworkTemplateDismissed
        /// 今日の家事・やり残している家事の行のメニューで操作を選んだ
        case menuActionSelected(HouseworkQuickAction, itemId: String)

    }

    enum Message {

        case action(Action)
        /// 「再読み込み」で購読し直し終えた
        case retryFinished

    }

    public private(set) var context: Context
    public private(set) var state = State()
    /// ダッシュボードの「今日の家事」
    public let today: TodayHouseworkViewModel
    /// ダッシュボードの貢献度のサマリーカード
    public let contributionSummary: ContributionSummaryViewModel
    /// ダッシュボードの「やり残している家事」
    public let pastIncomplete: PastIncompleteHouseworkViewModel
    /// ダッシュボードの励ましのカード
    public let encouragement: EncouragementCommentViewModel
    /// 今日の家事・やり残している家事の行のクイックアクション
    public let quickActions: HouseworkQuickActionViewModel

    @ObservationIgnored private let houseworkListStore: HouseworkListStore
    @ObservationIgnored private let contributionStore: ContributionStore
    @ObservationIgnored private let cohabitantStore: CohabitantStore
    @ObservationIgnored private let analyticsClient: AnalyticsClient
    @ObservationIgnored private let tasks: TaskTracker
    /// グループと家事を購読し直す。購読はダッシュボードの外（`HomeView`）が持つため、外から渡す
    /// - Note: 処理は最初に作ったときのものを持ち続けるため、日付・アカウント・プランは処理に捕まえさせず、押した時点の`context`を渡す
    @ObservationIgnored private let resubscribe: @MainActor (Context) async -> Void

    /// - Parameter resubscribe: 「再読み込み」で、渡した時点の日付・アカウント・プランでグループと家事を購読し直す処理
    public init(
        context: Context,
        houseworkListStore: HouseworkListStore,
        contributionStore: ContributionStore,
        cohabitantStore: CohabitantStore,
        encouragementCommentStore: EncouragementCommentStore,
        encouragementDisplayRecordClient: EncouragementDisplayRecordClient,
        analyticsClient: AnalyticsClient,
        intentDonationClient: IntentDonationClient,
        calendar: Calendar,
        tasks: TaskTracker,
        resubscribe: @escaping @MainActor (Context) async -> Void
    ) {
        self.context = context
        self.houseworkListStore = houseworkListStore
        self.contributionStore = contributionStore
        self.cohabitantStore = cohabitantStore
        self.analyticsClient = analyticsClient
        self.tasks = tasks
        self.resubscribe = resubscribe
        let quickActions = HouseworkQuickActionViewModel(
            context: Self.quickActionContext(context),
            step: .dashboard,
            houseworkListStore: houseworkListStore,
            calendar: calendar,
            tasks: tasks
        )
        self.quickActions = quickActions
        today = .init(
            context: Self.todayContext(context),
            houseworkListStore: houseworkListStore,
            calendar: calendar,
            tasks: tasks,
            // 完了にするシートを閉じた後の失敗は、行のクイックアクションの失敗と同じアラートで出す
            onCompletionFailed: { quickActions.send(.completionFailed($0)) }
        )
        contributionSummary = .init(
            context: Self.contributionContext(context),
            contributionStore: contributionStore,
            analyticsClient: analyticsClient,
            intentDonationClient: intentDonationClient,
            calendar: calendar,
            tasks: tasks
        )
        pastIncomplete = .init(
            context: Self.pastIncompleteContext(context),
            houseworkListStore: houseworkListStore,
            calendar: calendar,
            tasks: tasks,
            onCompletionFailed: { quickActions.send(.completionFailed($0)) }
        )
        encouragement = .init(
            context: Self.encouragementContext(context),
            houseworkListStore: houseworkListStore,
            encouragementCommentStore: encouragementCommentStore,
            displayRecordClient: encouragementDisplayRecordClient,
            analyticsClient: analyticsClient,
            calendar: calendar
        )
    }

    /// 広告を出すか
    public var showsAdvertisement: Bool {
        AdDisplayPolicy.shouldShowAds(isPremium: context.isPremium, isEnabled: context.isAdsEnabled)
    }

    /// 家事テンプレートを勧めるバナーを出すか
    public var showsTemplateBanner: Bool {
        !context.hasTemplate
    }

    /// 今日の家事・やり残している家事の行のメニューに出す操作
    /// - Note: 未完了の家事だけを並べるため、ありがとうと手伝った人の追加は出ない
    public func menuActions(for item: HouseworkBoardItem) -> [HouseworkQuickAction] {
        quickActions.menuActions(for: item, canAddHelper: false)
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

private extension DashboardViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case .retryFinished:
            // 同じエラーが再発すると購読の状態が変わらず`loadStateChanged`が届かないため、終えた時点の状態で組み直す
            applyLoadStates()
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case let .contextChanged(context):
            self.context = context
            today.send(.contextChanged(Self.todayContext(context)))
            contributionSummary.send(.contextChanged(Self.contributionContext(context)))
            pastIncomplete.send(.contextChanged(Self.pastIncompleteContext(context)))
            encouragement.send(.contextChanged(Self.encouragementContext(context)))
            quickActions.send(.contextChanged(Self.quickActionContext(context)))

        case .loadStateChanged:
            applyLoadStates()

        case .retryTapped:
            state.isLoading = true
            // プランが変わっていれば、そのプランで閲覧できる期間で取り直す
            let context = context
            tasks.run {
                await self.resubscribe(context)
                self.update(.retryFinished)
            }

        case .removeAdsPromotionTapped:
            analyticsClient.log(.advertisement(step: .dashboard))
            state.isShowingPaywall = true

        case .paywallDismissed:
            state.isShowingPaywall = false

        case .templateBannerTapped:
            state.isShowingHouseworkTemplate = true

        case .houseworkTemplateDismissed:
            state.isShowingHouseworkTemplate = false

        case let .menuActionSelected(quickAction, itemId):
            menuActionSelected(quickAction, itemId: itemId)
        }
    }

    /// 「完了にする」は、その行を持つ子のViewModelが完了にするシートを出す。それ以外はその場で書き込む
    func menuActionSelected(_ quickAction: HouseworkQuickAction, itemId: String) {
        if let item = today.summary.incompleteItems.first(where: { $0.id == itemId }) {
            if quickAction == .complete {
                today.send(.completeTapped(itemId: itemId))
            } else {
                quickActions.send(.actionSelected(quickAction, item: item))
            }
            return
        }
        guard let item = pastIncomplete.list.sections.lazy.flatMap(\.items).first(where: { $0.id == itemId }) else {
            return
        }
        if quickAction == .complete {
            pastIncomplete.send(.completeTapped(itemId: itemId))
        } else {
            quickActions.send(.actionSelected(quickAction, item: item))
        }
    }

    /// 購読の状態から、読み込み中・失敗の表示を組み直す
    func applyLoadStates() {
        let loadStates = [contributionStore.loadState, cohabitantStore.loadState, houseworkListStore.loadState]
        // どれかが失敗していれば、読み込み中は解除してエラーを出す
        let failure = loadStates.lazy.compactMap { state -> DomainError? in
            guard case let .failed(error) = state else { return nil }
            return error
        }.first
        if let failure {
            state.loadFailure = failure
            state.isLoading = false
            return
        }
        state.loadFailure = nil
        // 購読の初回の読み込みを終えるまで、読み込み中にする
        state.isLoading = loadStates.contains { $0 != .loaded }
    }

    static func todayContext(_ context: Context) -> TodayHouseworkViewModel.Context {
        .init(now: context.now, template: context.template, members: context.members, account: context.account)
    }

    static func contributionContext(_ context: Context) -> ContributionSummaryViewModel.Context {
        .init(
            now: context.now,
            members: context.members,
            account: context.account,
            isPremium: context.isPremium,
            isAdsEnabled: context.isAdsEnabled
        )
    }

    static func encouragementContext(_ context: Context) -> EncouragementCommentViewModel.Context {
        .init(now: context.now, template: context.template, members: context.members, account: context.account)
    }

    static func quickActionContext(_ context: Context) -> HouseworkQuickActionViewModel.Context {
        .init(account: context.account, now: context.now, templateContext: context.templateContext)
    }

    static func pastIncompleteContext(_ context: Context) -> PastIncompleteHouseworkViewModel.Context {
        .init(
            now: context.now,
            members: context.members,
            account: context.account,
            storagePolicy: .init(isPremium: context.isPremium)
        )
    }

}
