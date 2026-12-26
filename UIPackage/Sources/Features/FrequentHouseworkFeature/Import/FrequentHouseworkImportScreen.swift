//
//  FrequentHouseworkImportScreen.swift
//  LocalPackage
//

import FrequentHouseworkFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// テンプレートの家事をいつもの家事に取り込むシート
///
/// 状態と判断は`FrequentHouseworkImportViewModel`にあり、ここでは状態を読んで`send(_:)`するだけにする。
/// - Note: 管理画面の「⋯」と空状態から開く
struct FrequentHouseworkImportScreen: View {

    @Environment(\.houseworkTemplateContext) var templateContext
    @Environment(\.loginContext.cohabitantId) var cohabitantId
    @Environment(\.routeResolver) var router
    @Environment(SubscriptionStore.self) var subscriptionStore

    let viewModel: FrequentHouseworkImportViewModel

    var body: some View {
        FrequentHouseworkImportView(
            candidates: viewModel.candidates,
            checkedTitles: viewModel.checkedTitles,
            importCount: state.selection.selectedCount,
            onTapClose: { viewModel.send(.closeTapped) },
            onTapCandidate: { viewModel.send(.candidateTapped(title: $0.id)) },
            onTapImport: { viewModel.send(.importTapped) }
        )
        .frequentHouseworkLimitAlert(
            isPresented: isPresentedLimitAlert,
            onTapUpgrade: { viewModel.send(.upgradeTapped) }
        )
        .fullScreenCoverOnIOS(
            isPresented: isPresentedPaywall,
            content: { router.resolve(.paywall(step: .frequentHouseworkLimit)) }
        )
        .commonError(content: errorContent)
        .fullScreenLoadingIndicator(LoadingStateStore(isLoading: state.isImporting))
        .trackScreenView(.frequentHouseworkImport)
        .onChange(of: context) {
            viewModel.send(.contextChanged(context))
        }
    }

}

// MARK: - 表示内容

private extension FrequentHouseworkImportScreen {

    var state: FrequentHouseworkImportViewModel.State {
        viewModel.state
    }

    var context: FrequentHouseworkImportViewModel.Context {
        .init(
            cohabitantId: cohabitantId,
            isPremium: subscriptionStore.isPremium,
            templateDays: templateContext.houseworkTemplate
        )
    }

    var isPresentedLimitAlert: Binding<Bool> {
        dismissBinding(isPresented: state.isPresentedLimitAlert, onDismiss: .limitAlertDismissed)
    }

    var isPresentedPaywall: Binding<Bool> {
        dismissBinding(isPresented: state.isPresentedPaywall, onDismiss: .paywallDismissed)
    }

    var errorContent: Binding<DomainErrorAlertContent> {
        .init(
            get: { .init(isPresenting: state.error != nil, error: state.error) },
            set: { newValue in
                if !newValue.isPresenting {
                    viewModel.send(.errorDismissed)
                }
            }
        )
    }

    /// 表示を閉じたことをActionで送るBinding
    func dismissBinding(isPresented: Bool, onDismiss: FrequentHouseworkImportViewModel.Action) -> Binding<Bool> {
        .init(
            get: { isPresented },
            set: { newValue in
                if !newValue {
                    viewModel.send(onDismiss)
                }
            }
        )
    }

}
