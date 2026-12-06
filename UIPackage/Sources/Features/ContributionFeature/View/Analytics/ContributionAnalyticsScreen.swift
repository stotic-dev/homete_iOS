//
//  ContributionAnalyticsScreen.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/04/29.
//

import ContributionFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

public struct ContributionAnalyticsScreen: View {

    @Environment(\.appDependencies.analyticsClient) var analyticsClient
    @Environment(ContributionStore.self) var contributionStore
    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(\.isAdsEnabled) var isAdsEnabled
    @Environment(\.cohabitantMembers) var members
    @Environment(\.calendar) var calendar
    @Environment(\.now) var now
    @Environment(\.loginContext) var loginContext
    @Environment(\.routeResolver) var router
    @Environment(\.houseworkStoragePolicy) var storagePolicy
    @LoadingState var loadingState

    @State var selectedPeriod: DisplayPointPeriod
    @State var analytics: ContributionAnalytics?
    @State var isShowPaywall = false
    /// 表示中のPaywallがどの導線から開かれたか。閉じたときのpaywallイベント送信で使う
    @State var paywallStep: PaywallAnalyticsStep = .boardAd

    /// - Parameter now: 最初に表示する期間（直近1ヶ月）の基準日。環境の現在日時を渡す
    init(now: Date) {
        _selectedPeriod = State(initialValue: .init(type: .month, anchor: now))
    }

    public static func make(now: Date) -> some View {
        ContributionAnalyticsScreen(now: now)
    }

    public var body: some View {
        ContributionAnalyticsView(
            selectedPeriod: $selectedPeriod,
            analytics: analytics,
            myUserId: loginContext.account.id,
            latestAchievedDate: contributionStore.contiribution.latestAchievedDate,
            isShowAd: AdDisplayPolicy.shouldShowAds(
                isPremium: subscriptionStore.isPremium,
                isEnabled: isAdsEnabled
            ),
            onUpgradeTapped: { tappedUpgradeButton() },
            onTapRemoveAdsLink: { tappedRemoveAdsLink() }
        )
        .navigationTitle(.localized("家事の記録"))
        .softTopScrollEdgeEffect()
        .task(id: contributionStore.contiribution) {
            await onChangeContribution()
        }
        .onChange(of: selectedPeriod) {
            loadingState.task {
                await onChangePeriod()
            }
        }
        .fullScreenCoverOnIOS(
            isPresented: $isShowPaywall,
            content: { router.resolve(.paywall(step: paywallStep)) }
        )
        .trackScreenView(.contributionAnalytics)
    }

}

private extension ContributionAnalyticsScreen {

    func tappedRemoveAdsLink() {
        analyticsClient.log(.advertisement(step: .contributionAnalytics))
        showPaywall(from: .boardAd)
    }

    func tappedUpgradeButton() {
        showPaywall(from: .contributionStorageLimit)
    }

    func showPaywall(from step: PaywallAnalyticsStep) {
        paywallStep = step
        isShowPaywall = true
    }

    func onChangeContribution() async {
        let contribution = contributionStore.contiribution
        analytics = await .make(
            contribution: contribution,
            members: members,
            displayPeriod: selectedPeriod,
            calendar: calendar
        )
    }

    func onChangePeriod() async {
        // 取得済み期間より過去に遡られた場合は、不足分をフェッチしてから集計し直す
        await fetchIfNeeded()
        let contribution = contributionStore.contiribution
        analytics = await analytics?.updatePeriod(
            displayPeriod: selectedPeriod,
            members: members,
            contribution: contribution,
            calendar: calendar
        )
    }

    /// 表示しようとしている期間が閲覧可能な範囲内であれば、未取得分を追加でフェッチする
    func fetchIfNeeded() async {
        guard let cohabitantId = loginContext.cohabitantId,
              let range = selectedPeriod.calcDateRange(calendar: calendar),
              storagePolicy.isViewable(range.lowerBound, currentDate: now, calendar: calendar) else { return }

        await contributionStore.fetchIfNeeded(
            until: range.lowerBound,
            cohabitantId: cohabitantId,
            calendar: calendar
        )
    }

}
