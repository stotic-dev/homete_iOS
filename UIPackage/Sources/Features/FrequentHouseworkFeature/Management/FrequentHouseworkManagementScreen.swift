//
//  FrequentHouseworkManagementScreen.swift
//  LocalPackage
//

import FrequentHouseworkFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// いつもの家事の管理画面
///
/// 状態と判断は`FrequentHouseworkManagementViewModel`にあり（doc/adr/0072）、ここでは状態を読んで`send(_:)`するだけにする。
/// - Note: ホームの「おすすめの設定」・設定画面・選ぶ部品の「管理」から、`AppRoute.frequentHouseworkManagement`で開く
public struct FrequentHouseworkManagementScreen: View {

    @Environment(\.dismiss) var dismiss
    @Environment(\.houseworkTemplateContext) var templateContext
    @Environment(\.loginContext.cohabitantId) var cohabitantId
    @Environment(\.routeResolver) var router
    @Environment(SubscriptionStore.self) var subscriptionStore

    @State var viewModel: FrequentHouseworkManagementViewModel

    /// いつもの家事の購読はログイン後にアプリが始めるので、Storeができるまでは読み込み中の画面を出す
    public static func make() -> some View {
        FrequentHouseworkManagementScreenLoader()
    }

    public var body: some View {
        NavigationStack {
            FrequentHouseworkManagementView(
                loadState: viewModel.loadState,
                sections: viewModel.sections,
                unusableItemIds: viewModel.unusableItemIds,
                limitStatus: viewModel.limitStatus,
                onTapClose: { viewModel.send(.closeTapped) },
                onTapAdd: { viewModel.send(.addTapped) },
                onTapManageCategories: { viewModel.send(.manageCategoriesTapped) },
                onTapImport: viewModel.canImportFromTemplate ? { viewModel.send(.importTapped) } : nil,
                onTapItem: { viewModel.send(.itemTapped(id: $0.id)) },
                onDelete: { viewModel.send(.deleteTapped(id: $0.id)) },
                onMove: { viewModel.send(.itemsMoved(orderedIds: $0)) },
                onTapUpgrade: { viewModel.send(.upgradeTapped) },
                onRetry: { viewModel.send(.retryTapped) }
            )
            .navigationDestination(isPresented: isPresentedCategory) {
                if let category = viewModel.category {
                    FrequentHouseworkCategoryScreen(viewModel: category)
                }
            }
        }
        .frequentHouseworkEditSheet(edit)
        .sheet(item: importer) { importer in
            FrequentHouseworkImportScreen(viewModel: importer)
        }
        .frequentHouseworkLimitAlert(
            isPresented: isPresentedLimitAlert,
            onTapUpgrade: { viewModel.send(.upgradeTapped) }
        )
        .fullScreenCoverOnIOS(
            isPresented: isPresentedPaywall,
            content: { router.resolve(.paywall(step: .frequentHouseworkLimit)) }
        )
        .commonError(content: errorContent)
        .fullScreenLoadingIndicator(LoadingStateStore(isLoading: state.isSaving))
        .trackScreenView(.frequentHouseworkManagement)
        .onChange(of: context) {
            viewModel.send(.contextChanged(context))
        }
        .onChange(of: state.isDismissed) { _, isDismissed in
            if isDismissed {
                dismiss()
            }
        }
    }

}

// MARK: - 表示内容

private extension FrequentHouseworkManagementScreen {

    var state: FrequentHouseworkManagementViewModel.State {
        viewModel.state
    }

    var context: FrequentHouseworkManagementViewModel.Context {
        .init(
            cohabitantId: cohabitantId,
            isPremium: subscriptionStore.isPremium,
            templateDays: templateContext.houseworkTemplate
        )
    }

    /// 追加・編集のモーダル。下へスワイプして閉じたことはActionで送る
    var edit: Binding<FrequentHouseworkEditViewModel?> {
        .init(
            get: { viewModel.edit },
            set: { newValue in
                if newValue == nil {
                    viewModel.send(.editDismissed)
                }
            }
        )
    }

    /// 取り込みのシート。下へスワイプして閉じたことはActionで送る
    var importer: Binding<FrequentHouseworkImportViewModel?> {
        .init(
            get: { viewModel.importer },
            set: { newValue in
                if newValue == nil {
                    viewModel.send(.importDismissed)
                }
            }
        )
    }

    var isPresentedCategory: Binding<Bool> {
        dismissBinding(isPresented: viewModel.category != nil, onDismiss: .categoryDismissed)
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
    func dismissBinding(isPresented: Bool, onDismiss: FrequentHouseworkManagementViewModel.Action) -> Binding<Bool> {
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

// MARK: - 無料プランの上限の案内

extension View {

    /// 無料プランでいつもの家事の上限に達したことを案内するアラート
    /// - Note: 管理画面と取り込みのシートで同じ文言を出す
    func frequentHouseworkLimitAlert(isPresented: Binding<Bool>, onTapUpgrade: @escaping () -> Void) -> some View {
        alert(
            .localized("無料プランでは、いつもの家事を\(FrequentHouseworkLimitPolicy.freeLimit)件まで登録できます"),
            isPresented: isPresented
        ) {
            Button(.localized("プレミアムプランを見る")) {
                onTapUpgrade()
            }
            Button(.localized("閉じる"), role: .cancel) {}
        } message: {
            Text("プレミアムプランにすると、件数を気にせず登録できます。", bundle: #bundle)
        }
    }

}

// MARK: - 組み立て

/// Environmentの値とStoreから`FrequentHouseworkManagementViewModel`を作って、画面に渡す
private struct FrequentHouseworkManagementScreenLoader: View {

    @Environment(\.dismiss) var dismiss
    @Environment(\.houseworkTemplateContext) var templateContext
    @Environment(\.loginContext.cohabitantId) var cohabitantId
    @Environment(FrequentHouseworkStore.self) var store: FrequentHouseworkStore?
    @Environment(SubscriptionStore.self) var subscriptionStore

    var body: some View {
        if let store {
            FrequentHouseworkManagementScreen(
                viewModel: .init(
                    context: .init(
                        cohabitantId: cohabitantId,
                        isPremium: subscriptionStore.isPremium,
                        templateDays: templateContext.houseworkTemplate
                    ),
                    store: store,
                    makeMemoItemId: { UUID().uuidString }
                )
            )
        } else {
            loadingView()
        }
    }

    /// Storeができるまでの画面。書き込む操作は受け付けない
    func loadingView() -> some View {
        NavigationStack {
            FrequentHouseworkManagementView(
                loadState: .loading,
                sections: [],
                unusableItemIds: [],
                limitStatus: .init(policy: .init(isPremium: subscriptionStore.isPremium), count: 0),
                onTapClose: { dismiss() },
                onTapAdd: {},
                onTapManageCategories: {},
                onTapImport: nil,
                onTapItem: { _ in },
                onDelete: { _ in },
                onMove: { _ in },
                onTapUpgrade: {},
                onRetry: {}
            )
        }
        .trackScreenView(.frequentHouseworkManagement)
    }

}
