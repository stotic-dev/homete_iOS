//
//  ContributionAnalyticsViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 貢献度の分析画面（家事の記録）の状態と操作
///
/// iOSの`ContributionAnalyticsScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// 貢献度の正は`ContributionStore`で、`state.analytics`はそれを表示する期間で集計し直したもの。
/// 画面を出すかはサマリーカード（`ContributionSummaryViewModel`）が持つ。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集める。
@MainActor
@Observable
public final class ContributionAnalyticsViewModel: Identifiable {

    /// 集計・表示に使う、画面の外から決まる値
    public struct Context: Equatable, Sendable {

        public var now: Date
        public var members: CohabitantMemberList
        /// 操作している本人
        public var account: Account
        /// プレミアムプランを購読中か。閲覧できる期間と広告の表示が変わる
        public var isPremium: Bool
        /// Remote Configで広告が有効か
        public var isAdsEnabled: Bool

        public init(
            now: Date,
            members: CohabitantMemberList,
            account: Account,
            isPremium: Bool,
            isAdsEnabled: Bool
        ) {
            self.now = now
            self.members = members
            self.account = account
            self.isPremium = isPremium
            self.isAdsEnabled = isAdsEnabled
        }

    }

    public struct State: Equatable, Sendable {

        /// 表示している期間
        public var selectedPeriod: DisplayPointPeriod
        /// 表示している期間で集計した貢献度。集計を終えるまでは`nil`
        public var analytics: ContributionAnalytics?
        /// ペイウォールを出しているか
        public var isPresentedPaywall: Bool
        /// 最後に出したペイウォールの導線。閉じたときのpaywallイベントで使うため、閉じた後も残す
        public var paywallStep: PaywallAnalyticsStep

        public init(
            selectedPeriod: DisplayPointPeriod,
            analytics: ContributionAnalytics? = nil,
            isPresentedPaywall: Bool = false,
            paywallStep: PaywallAnalyticsStep = .boardAd
        ) {
            self.selectedPeriod = selectedPeriod
            self.analytics = analytics
            self.isPresentedPaywall = isPresentedPaywall
            self.paywallStep = paywallStep
        }

    }

    public enum Action: Equatable, Sendable {

        /// 現在日時・メンバー・アカウント・購読の状態・広告の設定が変わった
        case contextChanged(Context)
        /// `ContributionStore`の貢献度が変わった。出した時点の集計は、サマリーカードが出すときに送る
        case contributionChanged
        /// 週・月・年を選んだ
        case periodTypeSelected(DisplayPointPeriod.PeriodType)
        /// 前の期間へ戻るボタンを押した
        case previousPeriodTapped
        /// 次の期間へ進むボタンを押した
        case nextPeriodTapped
        /// 記録が無い期間で「直近のデータがある期間を表示」を押した
        case latestAchievedPeriodTapped
        /// 閲覧できる期間を超えたときの案内で、プレミアムプランへのボタンを押した
        case upgradeTapped
        /// 広告の「広告を非表示にする」を押した
        case removeAdsTapped
        case paywallDismissed

    }

    enum Message {

        case action(Action)
        /// 集計を終えた。`contribution`は集計に使った貢献度、`number`は始めた順の番号
        case analyticsCalculated(ContributionAnalytics, contribution: HouseworkContribution, number: Int)

    }

    public nonisolated let id = UUID()
    public private(set) var context: Context
    public private(set) var state: State
    /// サマリーカードが画面を閉じたか。以降に届いた操作・集計の結果は捨てる
    public private(set) var isClosed = false

    @ObservationIgnored private let contributionStore: ContributionStore
    @ObservationIgnored private let analyticsClient: AnalyticsClient
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let tasks: TaskTracker
    /// 始めた集計の数。最後に始めた集計の結果だけを反映するために使う
    @ObservationIgnored private var startedCalculationCount = 0
    /// `state.analytics`を集計したときの貢献度。期間を変えたとき、前の集計を使い回せるかを確かめるために使う
    @ObservationIgnored private var calculatedContribution: HouseworkContribution?

    /// - Parameter context: 最初に表示する期間は、`context.now`を基準日にした直近1ヶ月にする
    public init(
        context: Context,
        contributionStore: ContributionStore,
        analyticsClient: AnalyticsClient,
        calendar: Calendar,
        tasks: TaskTracker
    ) {
        self.context = context
        state = State(selectedPeriod: .init(type: .month, anchor: context.now))
        self.contributionStore = contributionStore
        self.analyticsClient = analyticsClient
        self.calendar = calendar
        self.tasks = tasks
    }

    /// 家事を達成した最新の日付。記録が無ければ`nil`
    public var latestAchievedDate: Date? {
        contributionStore.contiribution.latestAchievedDate
    }

    /// 表示している期間が、今日を基準日にした直近の期間か。次の期間へは進めない
    public var isLatestPeriod: Bool {
        calendar.isDate(state.selectedPeriod.anchor, inSameDayAs: context.now)
    }

    /// 表示している期間が、閲覧できる期間（無料プランの保存期間）より過去にはみ出しているか
    public var isOverStoragePeriod: Bool {
        guard let range = state.selectedPeriod.calcDateRange(calendar: calendar) else { return false }

        return !storagePolicy.isViewable(range.lowerBound, currentDate: context.now, calendar: calendar)
    }

    /// 記録が無いときの案内と「直近のデータがある期間を表示」を出すか。
    /// 集計を終えていて、期間中に記録が無く、保存期間の案内を出していないときだけ出す
    public var showsLatestAchievedPeriodButton: Bool {
        !isOverStoragePeriod && state.analytics?.isEmpty == true
    }

    /// 広告を出すか
    public var isShowAd: Bool {
        AdDisplayPolicy.shouldShowAds(isPremium: context.isPremium, isEnabled: context.isAdsEnabled)
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// サマリーカードが画面を閉じたときに呼ぶ。以降の操作・集計の結果を反映しない
    public func close() {
        isClosed = true
    }

}

private extension ContributionAnalyticsViewModel {

    var storagePolicy: HouseworkStoragePolicy {
        .init(isPremium: context.isPremium)
    }

    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case let .analyticsCalculated(analytics, contribution, number):
            // 期間を続けて切り替えると集計が並んで走る。先に始めた（前の期間・前の貢献度の）集計が後から終わっても反映しない
            guard number == startedCalculationCount else { return }
            state.analytics = analytics
            calculatedContribution = contribution
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case let .contextChanged(context):
            self.context = context

        case .contributionChanged:
            recalculate()

        case .periodTypeSelected, .previousPeriodTapped, .nextPeriodTapped, .latestAchievedPeriodTapped:
            selectPeriod(action)

        case .upgradeTapped:
            presentPaywall(from: .contributionStorageLimit)

        case .removeAdsTapped:
            analyticsClient.log(.advertisement(step: .contributionAnalytics))
            presentPaywall(from: .boardAd)

        case .paywallDismissed:
            state.isPresentedPaywall = false
        }
    }

    /// 表示する期間の選択
    func selectPeriod(_ action: Action) {
        switch action {
        case let .periodTypeSelected(type):
            var period = state.selectedPeriod
            period.type = type
            changePeriod(to: period)

        case .previousPeriodTapped:
            changePeriod(to: state.selectedPeriod.shiftPeriod(by: -1, calendar: calendar))

        case .nextPeriodTapped:
            // 今日より先の期間は無いので、今日を基準日にした直近の期間で止める
            guard !isLatestPeriod else { return }
            let shifted = state.selectedPeriod.shiftPeriod(by: 1, calendar: calendar)
            changePeriod(to: shifted.anchor > context.now ? .init(type: shifted.type, anchor: context.now) : shifted)

        case .latestAchievedPeriodTapped:
            guard let latestAchievedDate else { return }
            changePeriod(to: .init(type: state.selectedPeriod.type, anchor: min(latestAchievedDate, context.now)))

        default:
            break
        }
    }

    func presentPaywall(from step: PaywallAnalyticsStep) {
        state.paywallStep = step
        state.isPresentedPaywall = true
    }

    /// 今の貢献度を、表示している期間で集計し直す
    func recalculate() {
        let number = startCalculation()
        let contribution = contributionStore.contiribution
        let members = context.members
        let period = state.selectedPeriod
        let calendar = calendar
        tasks.run { [weak self] in
            let analytics = await ContributionAnalytics.make(
                contribution: contribution,
                members: members,
                displayPeriod: period,
                calendar: calendar
            )
            self?.update(.analyticsCalculated(analytics, contribution: contribution, number: number))
        }
    }

    /// 集計を始める。始めた順の番号を返す
    func startCalculation() -> Int {
        startedCalculationCount += 1
        return startedCalculationCount
    }

    /// 表示する期間を変え、取得済みより過去に遡ったなら不足分をフェッチしてから集計し直す
    func changePeriod(to period: DisplayPointPeriod) {
        guard period != state.selectedPeriod else { return }
        state.selectedPeriod = period
        let number = startCalculation()
        let calendar = calendar
        tasks.run { [weak self] in
            guard let self else { return }
            await fetchIfNeeded(for: period)
            let contribution = contributionStore.contiribution
            // `updatePeriod`は基準日が同じなら前の集計を使い回すので、前の集計が今の貢献度から作ったものでなければ、初めから集計する。
            // - 画面が出た直後の集計・貢献度が変わった後の集計を終える前に期間を変えた（その集計は反映しない）
            // - 追加でフェッチして貢献度が変わった
            let analytics = if let analytics = state.analytics, contribution == calculatedContribution {
                await analytics.updatePeriod(
                    displayPeriod: period,
                    members: context.members,
                    contribution: contribution,
                    calendar: calendar
                )
            } else {
                await ContributionAnalytics.make(
                    contribution: contribution,
                    members: context.members,
                    displayPeriod: period,
                    calendar: calendar
                )
            }
            update(.analyticsCalculated(analytics, contribution: contribution, number: number))
        }
    }

    /// 表示しようとしている期間が閲覧できる範囲内なら、未取得の分を追加でフェッチする
    func fetchIfNeeded(for period: DisplayPointPeriod) async {
        guard let cohabitantId = context.account.cohabitantId,
              let range = period.calcDateRange(calendar: calendar),
              storagePolicy.isViewable(range.lowerBound, currentDate: context.now, calendar: calendar) else { return }

        await contributionStore.fetchIfNeeded(until: range.lowerBound, cohabitantId: cohabitantId, calendar: calendar)
    }

}

/// iOSの`navigationDestination(item:)`で画面を出すため、同じインスタンスかどうかで比べる
extension ContributionAnalyticsViewModel: Hashable {

    public nonisolated static func == (
        lhs: ContributionAnalyticsViewModel,
        rhs: ContributionAnalyticsViewModel
    ) -> Bool {
        lhs.id == rhs.id
    }

    public nonisolated func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

}
