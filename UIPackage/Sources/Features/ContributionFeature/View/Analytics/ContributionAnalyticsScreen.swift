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

/// 貢献度の分析画面（家事の記録）
///
/// 状態と操作は`ContributionAnalyticsViewModel`が持ち（doc/adr/0072）、ここではペイウォールの表示と画面の計測を受け持つ。
/// 見た目は`ContributionAnalyticsView`に任せる。
public struct ContributionAnalyticsScreen: View {

    @Environment(ContributionStore.self) var contributionStore
    @Environment(\.routeResolver) var router

    let viewModel: ContributionAnalyticsViewModel

    /// - Parameter viewModel: サマリーカードの`ContributionSummaryViewModel`が出している分析画面のViewModel
    public init(viewModel: ContributionAnalyticsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ContributionAnalyticsView(
            selectedPeriod: viewModel.state.selectedPeriod,
            analytics: viewModel.state.analytics,
            myUserId: viewModel.context.account.id,
            members: viewModel.context.members,
            isLatestPeriod: viewModel.isLatestPeriod,
            isOverStoragePeriod: viewModel.isOverStoragePeriod,
            isShowAd: viewModel.isShowAd,
            onSelectPeriodType: { viewModel.send(.periodTypeSelected($0)) },
            onTapPreviousPeriod: { viewModel.send(.previousPeriodTapped) },
            onTapNextPeriod: { viewModel.send(.nextPeriodTapped) },
            onTapLatestAchievedPeriod: { viewModel.send(.latestAchievedPeriodTapped) },
            onUpgradeTapped: { viewModel.send(.upgradeTapped) },
            onTapRemoveAdsLink: { viewModel.send(.removeAdsTapped) },
            profileIcon: { storagePath, diameter in
                ProfileImageLoader(storagePath: storagePath, diameter: diameter) { image in
                    ProfileIcon(image: image, diameter: diameter)
                }
            }
        )
        .navigationTitle(.localized("家事の記録"))
        .softTopScrollEdgeEffect()
        // 出した時点の集計はViewModelが始めているが、出してからこの画面が表示されるまでに
        // 最初の購読が届くこともあるので、表示したときにも最新の貢献度で集計し直す
        .onChange(of: contributionStore.contiribution, initial: true) {
            viewModel.send(.contributionChanged)
        }
        .fullScreenCoverOnIOS(
            isPresented: isPresentedPaywall,
            content: { router.resolve(.paywall(step: viewModel.state.paywallStep)) }
        )
        .trackScreenView(.contributionAnalytics)
    }

}

private extension ContributionAnalyticsScreen {

    /// ペイウォールの表示状態。閉じたこともViewModelへ伝える
    var isPresentedPaywall: Binding<Bool> {
        .init(
            get: { viewModel.state.isPresentedPaywall },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.paywallDismissed)
                }
            }
        )
    }

}
