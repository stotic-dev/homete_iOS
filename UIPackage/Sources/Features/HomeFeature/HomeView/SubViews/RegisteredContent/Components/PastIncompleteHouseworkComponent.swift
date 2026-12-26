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
/// 一覧・完了にするシート・プレミアムでのさらに前の家事の読み込みは`PastIncompleteHouseworkViewModel`が持ち（doc/adr/0072）、
/// ここでは画面遷移とクイックアクションを受け持つ。見た目は`PastIncompleteHouseworkContent`に任せる。
struct PastIncompleteHouseworkComponent: View {

    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(\.adComponentResolver) var adComponentResolver
    @Environment(\.isAdsEnabled) var isAdsEnabled
    @Environment(\.registeredContentNavigationPath) var navigationPath

    /// ダッシュボードのViewModel（`DashboardViewModel.pastIncomplete`）。画面の外から決まる値はダッシュボードが渡す
    let viewModel: PastIncompleteHouseworkViewModel
    @State var postponeConfirmation: HouseworkPostponeConfirmation?
    @CommonError var commonError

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
                HouseworkQuickActionMenuComponent(
                    item: item,
                    step: .dashboard,
                    // 未完了の家事だけを並べるため、ありがとうと手伝った人の追加は選ばれない
                    canAddHelper: false,
                    onSelectComplete: { viewModel.send(.completeTapped(itemId: item.id)) },
                    onSelectThanks: {},
                    onSelectAddHelper: {},
                    onRequestPostponeConfirmation: { postponeConfirmation = $0 },
                    onError: { commonError = .init(error: $0) }
                )
            },
            advertisement: { _ in
                adComponentResolver.resolve(.banner(.dashboardTop))
            }
        )
        .sheet(item: completion) { completion in
            HouseworkCompleteSheet(viewModel: completion)
        }
        .houseworkPostponeConfirmation(
            $postponeConfirmation,
            step: .dashboard,
            onError: { commonError = .init(error: $0) }
        )
        .commonError(content: $commonError)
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
