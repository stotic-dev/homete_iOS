//
//  ContributionAnalyticsView.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/05/01.
//

import HometeModel
import HometeUI
import SwiftUI
#if canImport(Prefire)
import Prefire
#endif

public struct ContributionAnalyticsView<ProfileIconContent: View>: View {

    @Environment(\.calendar) var calendar
    @Environment(\.locale) var locale

    let selectedPeriod: DisplayPointPeriod
    let analytics: ContributionAnalytics?
    let myUserId: String
    /// ランキングに出すプロフィール画像の保存先を引くためのメンバー一覧
    let members: CohabitantMemberList
    let isLatestPeriod: Bool
    let isOverStoragePeriod: Bool
    let isShowAd: Bool
    let onSelectPeriodType: (DisplayPointPeriod.PeriodType) -> Void
    let onTapPreviousPeriod: () -> Void
    let onTapNextPeriod: () -> Void
    let onTapLatestAchievedPeriod: () -> Void
    let onUpgradeTapped: () -> Void
    let onTapRemoveAdsLink: () -> Void
    /// メンバーのプロフィール画像。保存先から読み込むため、ロジックを持つ側（`ContributionFeature`）が渡す
    let profileIcon: (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent

    /// - Parameters:
    ///   - isLatestPeriod: 表示している期間が、今日を基準日にした直近の期間か
    ///   - isOverStoragePeriod: 表示している期間が、閲覧できる期間より過去にはみ出しているか
    public init(
        selectedPeriod: DisplayPointPeriod,
        analytics: ContributionAnalytics?,
        myUserId: String,
        members: CohabitantMemberList,
        isLatestPeriod: Bool,
        isOverStoragePeriod: Bool,
        isShowAd: Bool,
        onSelectPeriodType: @escaping (DisplayPointPeriod.PeriodType) -> Void,
        onTapPreviousPeriod: @escaping () -> Void,
        onTapNextPeriod: @escaping () -> Void,
        onTapLatestAchievedPeriod: @escaping () -> Void,
        onUpgradeTapped: @escaping () -> Void,
        onTapRemoveAdsLink: @escaping () -> Void,
        @ViewBuilder profileIcon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent
    ) {
        self.members = members
        self.profileIcon = profileIcon
        self.selectedPeriod = selectedPeriod
        self.analytics = analytics
        self.myUserId = myUserId
        self.isLatestPeriod = isLatestPeriod
        self.isOverStoragePeriod = isOverStoragePeriod
        self.isShowAd = isShowAd
        self.onSelectPeriodType = onSelectPeriodType
        self.onTapPreviousPeriod = onTapPreviousPeriod
        self.onTapNextPeriod = onTapNextPeriod
        self.onTapLatestAchievedPeriod = onTapLatestAchievedPeriod
        self.onUpgradeTapped = onUpgradeTapped
        self.onTapRemoveAdsLink = onTapRemoveAdsLink
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: .space16) {
                if isOverStoragePeriod {
                    StoragePeriodLimitView(onUpgradeTapped: onUpgradeTapped)
                } else if let analytics {
                    if analytics.isEmpty {
                        emptyContent()
                    } else {
                        graphContent(analytics: analytics)
                    }
                }
            }
            .padding(.top, .space16)
            .padding(.bottom, .space24)
            .padding(.horizontal, .space16)
        }
        .background(.backgroundScreen)
        .safeAreaInset(edge: .top, spacing: 0) {
            AnalyticsPeriodHeader(
                selectedPeriod: selectedPeriod,
                isLatestPeriod: isLatestPeriod,
                onSelectPeriodType: onSelectPeriodType,
                onTapPrevious: onTapPreviousPeriod,
                onTapNext: onTapNextPeriod
            )
            .padding(.horizontal, .space16)
            .padding(.vertical, .space8)
        }
        .bottomAdBanner(.analyticsBottom, isPresented: isShowAd, onTapPromotionLink: onTapRemoveAdsLink)
    }

}

// MARK: SubView

private extension ContributionAnalyticsView {

    func graphContent(analytics: ContributionAnalytics) -> some View {
        // グラフとランキングを1つずつカードに載せ、ミルク色の地の上でまとまりが分かるようにする
        VStack(spacing: .space16) {
            pointGraph(pointData: analytics.currentList(calendar: calendar))
            ContributionPieChart(data: analytics.achieved())
                .frame(height: 240)
                .sectionCardStyle()
            AnalyticsRankingSection(
                pointRanking: analytics.ranking(
                    criterion: .point,
                    myUserId: myUserId,
                    calendar: calendar
                ),
                achievementRanking: analytics.ranking(
                    criterion: .achievement,
                    myUserId: myUserId,
                    calendar: calendar
                ),
                selectedPriodType: selectedPeriod.type,
                members: members,
                profileIcon: profileIcon
            )
            .sectionCardStyle()
        }
    }

    @ViewBuilder
    func pointGraph(pointData: AllUserViewablePointList) -> some View {
        PointsTimeSeriesChartView(viewableData: pointData)
            .frame(height: 240)
            .sectionCardStyle()
        CumulativePointsAreaChartView(viewableData: AllUserCumulativeData.make(
            list: pointData.list,
            displayPeriod: pointData.displayPeriod
        ))
        .frame(height: 240)
        .sectionCardStyle()
    }

    func emptyContent() -> some View {
        ContentUnavailableView {
            Label {
                Text("この期間に達成された家事はありません", bundle: #bundle)
            } icon: {
                HometteView(.cheer)
            }
        } description: {
            Text("期間を変えると、前の記録も見られます", bundle: #bundle)
        } actions: {
            Button(.localized("直近のデータがある期間を表示")) {
                onTapLatestAchievedPeriod()
            }
            .primaryButtonStyle()
        }
    }

}

#if DEBUG
#Preview("ContributionAnalyticsView_週間", traits: .sizeThatFitsLayout) {
    let selectedPeriod = DisplayPointPeriod(
        type: .week,
        anchor: .previewDate(year: 2026, month: 4, day: 30)
    )
    ContributionAnalyticsView(
        selectedPeriod: selectedPeriod,
        analytics: .makeForPreview(type: .week),
        myUserId: "user1",
        members: .init(value: [], ownId: "user1"),
        isLatestPeriod: true,
        isOverStoragePeriod: false,
        isShowAd: true,
        onSelectPeriodType: { _ in },
        onTapPreviousPeriod: {},
        onTapNextPeriod: {},
        onTapLatestAchievedPeriod: {},
        onUpgradeTapped: {},
        onTapRemoveAdsLink: {},
        profileIcon: ProfileIcon.preview
    )
    .setupEnvironmentForPreview()
    .setupStorageEnvironmentForPreview(now: .previewDate(year: 2026, month: 4, day: 30))
    #if canImport(Prefire)
        .snapshot(perceptualPrecision: 0.95)
    #endif
}

#Preview("ContributionAnalyticsView_月間", traits: .sizeThatFitsLayout) {
    let selectedPeriod = DisplayPointPeriod(
        type: .month,
        anchor: .previewDate(year: 2026, month: 4, day: 30)
    )
    ContributionAnalyticsView(
        selectedPeriod: selectedPeriod,
        analytics: .makeForPreview(type: .month),
        myUserId: "user1",
        members: .init(value: [], ownId: "user1"),
        isLatestPeriod: true,
        isOverStoragePeriod: false,
        isShowAd: true,
        onSelectPeriodType: { _ in },
        onTapPreviousPeriod: {},
        onTapNextPeriod: {},
        onTapLatestAchievedPeriod: {},
        onUpgradeTapped: {},
        onTapRemoveAdsLink: {},
        profileIcon: ProfileIcon.preview
    )
    .setupEnvironmentForPreview()
    .setupStorageEnvironmentForPreview(now: .previewDate(year: 2026, month: 4, day: 30))
    #if canImport(Prefire)
        .snapshot(perceptualPrecision: 0.95)
    #endif
}

#Preview("ContributionAnalyticsView_年間", traits: .sizeThatFitsLayout) {
    let selectedPeriod = DisplayPointPeriod(
        type: .year,
        anchor: .previewDate(year: 2026, month: 4, day: 30)
    )
    ContributionAnalyticsView(
        selectedPeriod: selectedPeriod,
        analytics: .makeForPreview(type: .year),
        myUserId: "user1",
        members: .init(value: [], ownId: "user1"),
        isLatestPeriod: true,
        isOverStoragePeriod: false,
        isShowAd: true,
        onSelectPeriodType: { _ in },
        onTapPreviousPeriod: {},
        onTapNextPeriod: {},
        onTapLatestAchievedPeriod: {},
        onUpgradeTapped: {},
        onTapRemoveAdsLink: {},
        profileIcon: ProfileIcon.preview
    )
    .setupEnvironmentForPreview()
    .setupStorageEnvironmentForPreview(now: .previewDate(year: 2026, month: 4, day: 30))
    #if canImport(Prefire)
        .snapshot(perceptualPrecision: 0.95)
    #endif
}

#Preview("ContributionAnalyticsView_空表示", traits: .sizeThatFitsLayout) {
    let selectedPeriod = DisplayPointPeriod(
        type: .month,
        anchor: .previewDate(year: 2026, month: 4, day: 30)
    )
    ContributionAnalyticsView(
        selectedPeriod: selectedPeriod,
        analytics: .makeForTest(displayPeriod: selectedPeriod),
        myUserId: "user1",
        members: .init(value: [], ownId: "user1"),
        isLatestPeriod: true,
        isOverStoragePeriod: false,
        isShowAd: true,
        onSelectPeriodType: { _ in },
        onTapPreviousPeriod: {},
        onTapNextPeriod: {},
        onTapLatestAchievedPeriod: {},
        onUpgradeTapped: {},
        onTapRemoveAdsLink: {},
        profileIcon: ProfileIcon.preview
    )
    .setupEnvironmentForPreview()
    .setupStorageEnvironmentForPreview(now: .previewDate(year: 2026, month: 4, day: 30))
}

#Preview("ContributionAnalyticsView_保存期間外", traits: .sizeThatFitsLayout) {
    let selectedPeriod = DisplayPointPeriod(
        type: .month,
        anchor: .previewDate(year: 2025, month: 4, day: 30)
    )
    ContributionAnalyticsView(
        selectedPeriod: selectedPeriod,
        analytics: .makeForPreview(type: .month),
        myUserId: "user1",
        members: .init(value: [], ownId: "user1"),
        isLatestPeriod: false,
        isOverStoragePeriod: true,
        isShowAd: true,
        onSelectPeriodType: { _ in },
        onTapPreviousPeriod: {},
        onTapNextPeriod: {},
        onTapLatestAchievedPeriod: {},
        onUpgradeTapped: {},
        onTapRemoveAdsLink: {},
        profileIcon: ProfileIcon.preview
    )
    .setupEnvironmentForPreview()
    .setupStorageEnvironmentForPreview(
        now: .previewDate(year: 2026, month: 4, day: 30),
        storagePolicy: .free
    )
    #if canImport(Prefire)
    .snapshot(perceptualPrecision: 0.95)
    #endif
}
#endif
