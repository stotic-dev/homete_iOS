//
//  ContributionSnapshot.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// ダッシュボードの貢献度のサマリーカード
public struct ContributionSummarySnapshot: Codable, Equatable, Sendable {

    public struct Member: Codable, Equatable, Sendable {

        public var userId: String
        /// 今月もらったポイント
        public var point: Int
        /// 今月終えた家事の数
        public var achievedCount: Int
        /// 名前の横に出すプロフィール画像の保存先。画像を登録していなければ`nil`
        public var profileImageStoragePath: String?

        public init(userId: String, point: Int, achievedCount: Int, profileImageStoragePath: String? = nil) {
            self.userId = userId
            self.point = point
            self.achievedCount = achievedCount
            self.profileImageStoragePath = profileImageStoragePath
        }

    }

    /// メンバーごとの今月の集計（メンバー一覧の並び順）。集計を終えるまでは空
    public var members: [Member]

    public init(members: [Member]) {
        self.members = members
    }

    @MainActor
    init(_ viewModel: ContributionSummaryViewModel) {
        self.init(members: viewModel.state.summary.items.map {
            .init(
                userId: $0.userId,
                point: $0.monthlyPoint.value,
                achievedCount: $0.achievedCount,
                profileImageStoragePath: $0.profileImageStoragePath
            )
        })
    }

}

/// 貢献度の分析画面（家事の記録）
public struct ContributionAnalyticsSnapshot: Codable, Equatable, Sendable {

    public struct RankItem: Codable, Equatable, Sendable {

        public var rank: Int
        public var userId: String
        /// ポイントのランキングならポイントの合計、達成数のランキングなら達成数
        public var total: Int

        public init(rank: Int, userId: String, total: Int) {
            self.rank = rank
            self.userId = userId
            self.total = total
        }

    }

    /// 表示している期間で集計した貢献度
    public struct Analytics: Codable, Equatable, Sendable {

        /// 期間中に家事を達成したメンバーが一人もいないか
        public var isEmpty: Bool
        public var pointRanking: [RankItem]
        public var achievementRanking: [RankItem]

        public init(isEmpty: Bool, pointRanking: [RankItem], achievementRanking: [RankItem]) {
            self.isEmpty = isEmpty
            self.pointRanking = pointRanking
            self.achievementRanking = achievementRanking
        }

    }

    /// `week`・`month`・`year`
    public var periodType: String
    /// 表示している期間の最初の日と最後の日（yyyy-MM-dd）
    public var periodStart: String
    public var periodEnd: String
    /// 今日を基準日にした直近の期間か。次の期間へは進めない
    public var isLatestPeriod: Bool
    /// 閲覧できる期間（無料プランの保存期間）より過去にはみ出しているか。はみ出していると、集計の代わりに案内を出す
    public var isOverStoragePeriod: Bool
    public var isShowAd: Bool
    /// 集計を終えるまでは`nil`
    public var analytics: Analytics?
    public var isPresentedPaywall: Bool
    /// 最後に出したペイウォールの導線（`PaywallAnalyticsStep`の値）
    public var paywallStep: String

    public init(
        periodType: String,
        periodStart: String,
        periodEnd: String,
        isLatestPeriod: Bool,
        isOverStoragePeriod: Bool,
        isShowAd: Bool,
        analytics: Analytics?,
        isPresentedPaywall: Bool = false,
        paywallStep: String = PaywallAnalyticsStep.boardAd.rawValue
    ) {
        self.periodType = periodType
        self.periodStart = periodStart
        self.periodEnd = periodEnd
        self.isLatestPeriod = isLatestPeriod
        self.isOverStoragePeriod = isOverStoragePeriod
        self.isShowAd = isShowAd
        self.analytics = analytics
        self.isPresentedPaywall = isPresentedPaywall
        self.paywallStep = paywallStep
    }

    @MainActor
    init(_ viewModel: ContributionAnalyticsViewModel, calendar: Calendar) {
        let state = viewModel.state
        let range = state.selectedPeriod.calcDateRange(calendar: calendar)
        self.init(
            periodType: SnapshotName.periodType(state.selectedPeriod.type),
            periodStart: range.map { SnapshotName.day($0.lowerBound, calendar: calendar) } ?? "",
            periodEnd: range.map { SnapshotName.day($0.upperBound, calendar: calendar) } ?? "",
            isLatestPeriod: viewModel.isLatestPeriod,
            isOverStoragePeriod: viewModel.isOverStoragePeriod,
            isShowAd: viewModel.isShowAd,
            analytics: state.analytics.map { analytics in
                .init(
                    isEmpty: analytics.isEmpty,
                    pointRanking: Self.ranking(analytics, .point, viewModel: viewModel, calendar: calendar),
                    achievementRanking: Self.ranking(analytics, .achievement, viewModel: viewModel, calendar: calendar)
                )
            },
            isPresentedPaywall: state.isPresentedPaywall,
            paywallStep: state.paywallStep.rawValue
        )
    }

}

private extension ContributionAnalyticsSnapshot {

    @MainActor
    static func ranking(
        _ analytics: ContributionAnalytics,
        _ criterion: ContributionAnalyticsRankingCriterion,
        viewModel: ContributionAnalyticsViewModel,
        calendar: Calendar
    ) -> [RankItem] {
        analytics.ranking(criterion: criterion, myUserId: viewModel.context.account.id, calendar: calendar)
            .map { .init(rank: $0.rank, userId: $0.userId, total: $0.totalValue) }
    }

}
