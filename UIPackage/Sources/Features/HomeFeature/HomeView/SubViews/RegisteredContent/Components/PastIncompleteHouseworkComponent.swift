//
//  PastIncompleteHouseworkComponent.swift
//  homete
//

import HomeFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeModel
import HometeUI
import HouseworkFeature
import HouseworkFeatureUI
import SwiftUI

/// ダッシュボードの「やり残している家事」
///
/// 一覧・完了にするシート・プレミアムでのさらに前の家事の読み込みは`PastIncompleteHouseworkViewModel`が、
/// 行のクイックアクションは`DashboardViewModel`が持ち（doc/adr/0072）、ここでは画面遷移を受け持つ。
/// 見た目は`PastIncompleteHouseworkContent`に任せる。
struct PastIncompleteHouseworkComponent: View {

    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(\.adComponentResolver) var adComponentResolver
    @Environment(\.isAdsEnabled) var isAdsEnabled
    @Environment(\.registeredContentNavigationPath) var navigationPath

    /// ダッシュボードのViewModel（`DashboardViewModel.pastIncomplete`）。画面の外から決まる値はダッシュボードが渡す
    let viewModel: PastIncompleteHouseworkViewModel
    /// 行のメニューに出す操作（`DashboardViewModel.menuActions(for:)`）
    let menuActions: (HouseworkBoardItem) -> [HouseworkQuickAction]
    /// 行のメニューで操作を選んだことを、ダッシュボードへ伝える
    let onSelectMenuAction: (HouseworkQuickAction, HouseworkBoardItem) -> Void

    var body: some View {
        PastIncompleteHouseworkContent(
            list: viewModel.list,
            showsAdvertisement: AdDisplayPolicy.shouldShowAds(
                isPremium: subscriptionStore.isPremium,
                isEnabled: isAdsEnabled
            ),
            isLoadingOlder: viewModel.state.olderPeriod == .loading,
            olderPeriodLoadCount: viewModel.state.olderPeriodLoadCount,
            onTapItem: { navigationPath.push(.houseworkDetail($0)) },
            onTapComplete: { viewModel.send(.completeTapped(itemId: $0.id)) },
            onAppearEnd: { viewModel.send(.endAppeared) },
            rowMenu: { item in
                // 長押しのメニューと、その他ボタンのメニューで同じ中身を出す
                HouseworkQuickActionMenuContent(actions: menuActions(item)) {
                    onSelectMenuAction($0, item)
                }
            },
            advertisement: { _ in
                adComponentResolver.resolve(.banner(.dashboardTop))
            }
        )
        .sheet(item: completion) { completion in
            HouseworkCompleteSheet(viewModel: completion)
        }
    }

}

private extension PastIncompleteHouseworkComponent {

    /// 完了にするシートの表示状態。下へのスワイプで閉じたこともViewModelへ伝える
    var completion: Binding<HouseworkCompleteViewModel?> {
        .init(
            get: { viewModel.completion },
            set: { newValue in
                if newValue == nil {
                    viewModel.send(.completionDismissed)
                }
            }
        )
    }

}
