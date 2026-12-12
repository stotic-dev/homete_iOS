//
//  ContributionSummaryViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// ダッシュボードの貢献度のサマリーカードの状態と操作
///
/// iOSの`ContributionSummaryComponent`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// 貢献度の正は`ContributionStore`で、`state.summary`はそれを今月の分で集計したもの。
/// 分析画面を出すか（`analytics`）はこのViewModelを唯一の正にし、戻る操作で閉じたこともActionとして送る。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集める。
@MainActor
@Observable
public final class ContributionSummaryViewModel {

    /// 集計・表示に使う、画面の外から決まる値。分析画面にもそのまま渡す
    public typealias Context = ContributionAnalyticsViewModel.Context

    public struct State: Equatable, Sendable {

        /// 今月のメンバーごとのポイントと達成数
        public var summary: AllUserPointSummary

        public init(summary: AllUserPointSummary = .init()) {
            self.summary = summary
        }

    }

    public enum Action: Equatable, Sendable {

        /// 現在日時・メンバー・アカウント・購読の状態・広告の設定が変わった
        case contextChanged(Context)
        /// カードが出た。または`ContributionStore`の貢献度が変わった
        case contributionChanged
        /// 「もっと詳しく見る」を押した
        case analyticsTapped
        /// App Intentから分析画面を開くよう頼まれた
        case analyticsRequestedByRoute
        /// 分析画面から戻った
        case analyticsDismissed

    }

    enum Message {

        case action(Action)
        /// 集計を終えた。`number`は始めた順の番号
        case summaryCalculated(AllUserPointSummary, number: Int)

    }

    public private(set) var context: Context
    public private(set) var state = State()
    /// 出している分析画面
    public private(set) var analytics: ContributionAnalyticsViewModel?

    @ObservationIgnored private let contributionStore: ContributionStore
    @ObservationIgnored private let analyticsClient: AnalyticsClient
    @ObservationIgnored private let intentDonationClient: IntentDonationClient
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let tasks: TaskTracker
    /// 始めた集計の数。最後に始めた集計の結果だけを反映するために使う
    @ObservationIgnored private var startedCalculationCount = 0

    public init(
        context: Context,
        contributionStore: ContributionStore,
        analyticsClient: AnalyticsClient,
        intentDonationClient: IntentDonationClient,
        calendar: Calendar,
        tasks: TaskTracker
    ) {
        self.context = context
        self.contributionStore = contributionStore
        self.analyticsClient = analyticsClient
        self.intentDonationClient = intentDonationClient
        self.calendar = calendar
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

private extension ContributionSummaryViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .summaryCalculated(summary, number):
            // 貢献度・メンバーが続けて変わると集計が並んで走る。先に始めた集計が後から終わっても反映しない
            guard number == startedCalculationCount else { return }
            state.summary = summary
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case let .contextChanged(context):
            // 購読の状態・広告の設定だけが変わったなら、今月の集計は変わらない
            let needsRecalculation = context.now != self.context.now
                || context.members != self.context.members
                || context.account != self.context.account
            self.context = context
            analytics?.send(.contextChanged(context))
            if needsRecalculation {
                recalculate()
            }

        case .contributionChanged:
            recalculate()

        case .analyticsTapped:
            guard analytics == nil else { return }
            // 分析を見る習慣をSiriやロック画面で提案してもらえるよう、自分で開いたときだけ伝える。
            // App Intentから開いたときは、OSがIntentの実行として記録するため伝えない
            intentDonationClient.donateContributionSummary()
            presentAnalytics()

        case .analyticsRequestedByRoute:
            guard analytics == nil else { return }
            presentAnalytics()

        case .analyticsDismissed:
            analytics?.close()
            analytics = nil
        }
    }

    func presentAnalytics() {
        let analytics = ContributionAnalyticsViewModel(
            context: context,
            contributionStore: contributionStore,
            analyticsClient: analyticsClient,
            calendar: calendar,
            tasks: tasks
        )
        // 出した時点の貢献度で集計を始める。以降の貢献度の変化は分析画面が伝える
        analytics.send(.contributionChanged)
        self.analytics = analytics
    }

    /// 今の貢献度を、今月の分で集計し直す
    func recalculate() {
        startedCalculationCount += 1
        let number = startedCalculationCount
        let contributionStore = contributionStore
        let context = context
        let calendar = calendar
        tasks.run { [weak self] in
            // 最初の購読を反映する前に集計しても空になるだけなので、反映を待ってから集計する
            await contributionStore.waitUntilLoaded()
            let contribution = contributionStore.contiribution
            let summary = await Task.detached {
                contribution.calculatePointSummaries(
                    month: context.now,
                    calendar: calendar,
                    members: context.members,
                    myUserId: context.account.id
                )
            }.value
            self?.update(.summaryCalculated(summary, number: number))
        }
    }

}
