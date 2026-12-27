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
    /// プレビューやチュートリアルでは注入されないため、無くても描画できるようにする
    @Environment(PendingRouteStore.self) var pendingRouteStore: PendingRouteStore?

    /// ダッシュボードのViewModel（`DashboardViewModel.contributionSummary`）。画面の外から決まる値はダッシュボードが渡す
    let viewModel: ContributionSummaryViewModel

    public init(viewModel: ContributionSummaryViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ContributionSummaryContent(
            summaries: viewModel.state.summary,
            onTapShowAnalytics: { viewModel.send(.analyticsTapped) },
            profileIcon: { storagePath, diameter in
                ProfileImageLoader(storagePath: storagePath, diameter: diameter) { image in
                    ProfileIcon(image: image, diameter: diameter)
                }
            }
        )
        .animation(.default, value: viewModel.state.summary)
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
