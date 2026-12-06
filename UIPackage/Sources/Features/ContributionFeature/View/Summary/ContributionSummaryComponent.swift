//
//  ContributionSummaryComponent.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/04/25.
//

import ContributionFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// ダッシュボードの貢献度のサマリーカード
///
/// 集計と分析画面を出すかは`ContributionSummaryViewModel`が持ち（doc/adr/0072）、
/// ここでは環境の値・Storeの変化・App Intentからの遷移をViewModelへ伝える。見た目は`ContributionSummaryContent`に任せる。
public struct ContributionSummaryComponent: View {

    @Environment(ContributionStore.self) var contributionStore
    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(\.cohabitantMembers) var members
    @Environment(\.loginContext.account) var account
    @Environment(\.now) var now
    @Environment(\.isAdsEnabled) var isAdsEnabled
    /// プレビューやチュートリアルでは注入されないため、無くても描画できるようにする
    @Environment(PendingRouteStore.self) var pendingRouteStore: PendingRouteStore?

    @State var viewModel: ContributionSummaryViewModel

    public static func make() -> some View {
        ContributionSummaryLoader()
    }

    public var body: some View {
        ContributionSummaryContent(summaries: viewModel.state.summary) {
            viewModel.send(.analyticsTapped)
        }
        .animation(.default, value: viewModel.state.summary)
        .onChange(of: context) { _, context in
            viewModel.send(.contextChanged(context))
        }
        .task(id: contributionStore.contiribution) {
            viewModel.send(.contributionChanged)
        }
        // App Intentから分析画面を開く。分析画面への遷移はこのコンポーネントが持っている
        .onChange(of: pendingRouteStore?.pendingRoute, initial: true) {
            if pendingRouteStore?.takeContributionAnalytics() == true {
                viewModel.send(.analyticsRequestedByRoute)
            }
        }
        .navigationDestination(item: analytics) { analytics in
            ContributionAnalyticsScreen(viewModel: analytics)
                .environment(contributionStore)
        }
    }

}

private extension ContributionSummaryComponent {

    /// 集計・表示に使う、画面の外から決まる値
    var context: ContributionSummaryViewModel.Context {
        .init(
            now: now,
            members: members,
            account: account,
            isPremium: subscriptionStore.isPremium,
            isAdsEnabled: isAdsEnabled
        )
    }

    /// 分析画面の表示状態。戻る操作で閉じたこともViewModelへ伝える
    var analytics: Binding<ContributionAnalyticsViewModel?> {
        .init(
            get: { viewModel.analytics },
            set: { newValue in
                if newValue == nil {
                    viewModel.send(.analyticsDismissed)
                }
            }
        )
    }

}

/// 環境の値から`ContributionSummaryViewModel`を作って、`ContributionSummaryComponent`に渡す
private struct ContributionSummaryLoader: View {

    @Environment(ContributionStore.self) var contributionStore
    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(\.cohabitantMembers) var members
    @Environment(\.loginContext.account) var account
    @Environment(\.now) var now
    @Environment(\.calendar) var calendar
    @Environment(\.isAdsEnabled) var isAdsEnabled
    @Environment(\.appDependencies) var appDependencies

    var body: some View {
        ContributionSummaryComponent(viewModel: .init(
            context: .init(
                now: now,
                members: members,
                account: account,
                isPremium: subscriptionStore.isPremium,
                isAdsEnabled: isAdsEnabled
            ),
            contributionStore: contributionStore,
            analyticsClient: appDependencies.analyticsClient,
            intentDonationClient: appDependencies.intentDonationClient,
            calendar: calendar,
            tasks: TaskTracker()
        ))
    }

}
