//
//  PaywallScreen.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import PaywallFeatureUI
import SwiftUI

/// プレミアムプランのPaywall
///
/// 状態とプランの取得・購入・復元は`PaywallViewModel`が持ち、このViewはつなぐだけにする。見た目は`PaywallView`が描く。
/// 表示直後に取得を始めるため、この画面自体はPreview（VRT）の対象にしない（常に取得中の見た目になる）。
/// - Note: 匿名ユーザーへのApple連携の要求と、購入者をアカウントに結び付ける準備は、呼び出し元（`PaywallGate`）で済ませておく
public struct PaywallScreen: View {

    @Environment(\.appDependencies.purchaseClient) var purchaseClient
    @Environment(\.appDependencies.errorReportClient) var errorReportClient
    @Environment(SubscriptionStore.self) var subscriptionStore

    /// 購入・復元を結び付けるアカウントのID
    let accountId: String
    let onClose: () -> Void

    public init(accountId: String, onClose: @escaping () -> Void) {
        self.accountId = accountId
        self.onClose = onClose
    }

    public var body: some View {
        PaywallContent(viewModel: .init(
            accountId: accountId,
            purchaseClient: purchaseClient,
            errorReportClient: errorReportClient,
            subscriptionStore: subscriptionStore,
            onFinish: { [onClose] in onClose() }
        ))
    }

}

/// ViewModelを作って持ち、`PaywallView`へつなぐ
private struct PaywallContent: View {

    @State var viewModel: PaywallViewModel

    init(viewModel: @autoclosure () -> PaywallViewModel) {
        _viewModel = State(wrappedValue: viewModel())
    }

    var body: some View {
        NavigationStack {
            PaywallView(
                phase: viewModel.state.phase,
                selectedPackageId: selectedPackageId,
                subscribedProductIdentifier: viewModel.subscribedProductIdentifier,
                onTapPurchase: { viewModel.send(.purchaseTapped) },
                onTapRestore: { viewModel.send(.restoreTapped) },
                onTapRetry: { viewModel.send(.retryTapped) },
                onTapClose: { viewModel.send(.closeTapped) }
            )
        }
        .fullScreenLoadingIndicator(isLoading: viewModel.state.isProcessing)
        .alert(
            alertTitle,
            isPresented: isPresentedAlert,
            presenting: viewModel.state.alert
        ) { _ in
            Button(.localized("OK")) {}
        } message: { alert in
            Text(alertMessage(alert))
        }
        .task {
            viewModel.send(.appeared)
        }
        // 上にシートなどを重ねて一時的に覆われただけでは閉じない（`onDisappear`で閉じると、戻っても操作を受け付けなくなる）
        .onDismantle {
            viewModel.close()
        }
    }

}

// MARK: UI定義

private extension PaywallContent {

    var alertTitle: LocalizedStringResource {
        switch viewModel.state.alert {
        case .restoreNotFound, .restoreFailed:
            .localized("購入の復元")

        case .purchaseFailed, .purchasePending, nil:
            .localized("プレミアムプラン")
        }
    }

    func alertMessage(_ alert: PaywallAlert) -> LocalizedStringResource {
        switch alert {
        case .purchaseFailed:
            .localized("購入できませんでした。通信状態をご確認のうえ、もう一度お試しください。")

        case .purchasePending:
            .localized("購入の承認を待っています。承認されると、プレミアムプランの特典が使えるようになります。")

        case .restoreNotFound:
            .localized("復元できる購入が見つかりませんでした")

        case .restoreFailed:
            .localized("購入の復元に失敗しました。時間をおいて再度お試しください")
        }
    }

}

// MARK: プレゼンテーションロジック

private extension PaywallContent {

    var selectedPackageId: Binding<String?> {
        Binding(
            get: { viewModel.state.selectedPackageId },
            set: { packageId in
                guard let packageId else { return }
                viewModel.send(.packageSelected(packageId))
            }
        )
    }

    var isPresentedAlert: Binding<Bool> {
        Binding(
            get: { viewModel.state.alert != nil },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.alertDismissed)
                }
            }
        )
    }

}
