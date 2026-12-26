//
//  SubscriptionManagementScreen.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SettingFeatureUI
import SwiftUI

/// 契約中プランの確認・変更・復元・解約導線をまとめた画面
///
/// 設定からpushで開くほか、契約中の人がPaywallを開いたときに、プランの一覧の代わりに単独で出す（`PaywallGate`）
public struct SubscriptionManagementScreen: View {

    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(\.loginContext) var loginContext

    /// 単独で出したときに閉じる。設定からpushしたときは`nil`
    let onClose: (() -> Void)?

    public init(onClose: @escaping () -> Void) {
        self.onClose = onClose
    }

    /// 設定からpushで開く
    init() {
        onClose = nil
    }

    public var body: some View {
        SubscriptionManagementContentScreen(
            viewModel: SubscriptionManagementViewModel(
                accountId: loginContext.account.id,
                subscriptionStore: subscriptionStore
            ),
            onClose: onClose
        )
    }

}

/// ViewModelを持ち、サブスクリプション管理を描く
private struct SubscriptionManagementContentScreen: View {

    @Environment(\.routeResolver) var router
    @State var viewModel: SubscriptionManagementViewModel
    let onClose: (() -> Void)?

    var body: some View {
        if let onClose {
            NavigationStack {
                content()
                    .leadingToolbarItem {
                        NavigationBarButton(label: .close) {
                            onClose()
                        }
                    }
            }
        } else {
            content()
        }
    }

}

// MARK: - UI定義

private extension SubscriptionManagementContentScreen {

    func content() -> some View {
        SubscriptionManagementView(
            plan: viewModel.plan,
            onTapChangePlan: { viewModel.send(.changePlanTapped) },
            onTapRestorePurchases: { viewModel.send(.restorePurchasesTapped) },
            onTapManageSubscription: { viewModel.send(.manageSubscriptionTapped) }
        )
        .fullScreenLoadingIndicator(isLoading: viewModel.state.isProcessing)
        .fullScreenCoverOnIOS(
            isPresented: isPresentedPaywall,
            content: {
                router.resolve(.paywall(step: .subscriptionManagement, isPlanChange: viewModel.isPlanChange))
            }
        )
        .alert(.localized("購入の復元"), isPresented: isPresentedRestoreResult) {
            Button("OK") {}
        } message: {
            Text(restoreResultMessage)
        }
        .trackScreenView(.subscriptionManagement)
    }

    var isPresentedPaywall: Binding<Bool> {
        Binding {
            viewModel.state.isPresentedPaywall
        } set: { isPresented in
            if !isPresented {
                viewModel.send(.paywallDismissed)
            }
        }
    }

    var isPresentedRestoreResult: Binding<Bool> {
        Binding {
            viewModel.state.restoreResult != nil
        } set: { isPresented in
            if !isPresented {
                viewModel.send(.restoreResultDismissed)
            }
        }
    }

    var restoreResultMessage: LocalizedStringResource {
        switch viewModel.state.restoreResult {
        case .restored:
            .localized("購入を復元しました")

        case .notFound:
            .localized("復元できる購入が見つかりませんでした")

        case .failed, .none:
            .localized("購入の復元に失敗しました。時間をおいて再度お試しください")
        }
    }

}
