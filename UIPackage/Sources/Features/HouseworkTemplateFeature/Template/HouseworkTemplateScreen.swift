//
//  HouseworkTemplateScreen.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/05/08.
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkTemplateFeatureUI
import SwiftUI

/// 家事テンプレートの画面
///
/// 状態と判断は`HouseworkTemplateViewModel`にあり（doc/adr/0072、doc/adr/0079）、ここでは状態を読んで`send(_:)`するだけにする。
/// 初めて開いたときのチュートリアルはここで扱う
public struct HouseworkTemplateScreen: View {

    @Environment(\.loginContext.account) var account
    @Environment(HouseworkTemplateListStore.self) var houseworkTemplateListStore
    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(\.isAdsEnabled) var isAdsEnabled
    @Environment(\.cohabitantMembers) var members
    @Environment(\.routeResolver) var router
    @Environment(\.dismiss) var dismiss

    @State var viewModel: HouseworkTemplateViewModel
    /// 初めて開いたときに出すチュートリアル
    @State var tutorialStore: ScreenTutorialStore<HouseworkTemplateTutorialStep>

    public static func make() -> some View {
        HouseworkTemplateScreenLoader()
    }

    public var body: some View {
        ZStack {
            templateContent()
            // スポットライトはチュートリアルの画面の中で閉じるので、後ろの本番の画面のUIは切り抜かれない
            if let step = tutorialStore.currentStep {
                tutorialView(step: step)
            }
        }
        .animation(.default, value: tutorialStore.currentStep)
        .fullScreenCoverOnIOS(
            isPresented: isPresentedPaywall,
            content: { router.resolve(.paywall(step: .templateAd)) }
        )
        .task(id: tutorialPrerequisiteLoadStates) {
            await startTutorialIfNeeded()
        }
        .task {
            await observeEditorExpiry()
        }
        .onAppear {
            viewModel.send(.appeared)
        }
        .onDisappear {
            viewModel.send(.disappeared)
        }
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

// MARK: - UI定義

private extension HouseworkTemplateScreen {

    func templateContent() -> some View {
        NavigationStack {
            templateView()
                .alert(
                    .localized("他メンバーのテンプレート更新が、あなたの変更と競合したので変更を破棄する必要があります。よろしいですか？"),
                    isPresented: isPresentedConflictAlert
                ) {
                    Button(.localized("破棄"), role: .destructive) {
                        withAnimation {
                            viewModel.send(.conflictDiscardConfirmed)
                        }
                    }
                    Button(.localized("キャンセル"), role: .cancel) {}
                }
                .alert(.localized("変更内容はまだ確定していません"), isPresented: isPresentedCloseConfirm) {
                    Button(.localized("閉じる"), role: .destructive) {
                        viewModel.send(.closeConfirmed)
                    }
                    Button(.localized("キャンセル"), role: .cancel) {}
                } message: {
                    Text("このまま閉じられると変更中の内容が破棄されます。\n変更を確定する場合は保存してから閉じてください。", bundle: #bundle)
                }
                .alert(.localized("編集前の状態に戻しますか？"), isPresented: isPresentedResetConfirm) {
                    Button(.localized("戻す"), role: .destructive) {
                        withAnimation {
                            viewModel.send(.resetConfirmed)
                        }
                    }
                    Button(.localized("キャンセル"), role: .cancel) {}
                } message: {
                    Text("現在の編集内容は破棄されます。", bundle: #bundle)
                }
                .commonError(content: errorContent)
                .fullScreenLoadingIndicator(LoadingStateStore(isLoading: state.isRetrying))
                .trackScreenView(.houseworkTemplate)
        }
        // 詳細をpushしている間も出せるよう、NavigationStackに付ける
        .houseworkTemplateItemEditSheet(itemEdit)
    }

    /// 一覧と、pushで開く家事の詳細
    func templateView() -> some View {
        HouseworkTemplateView(
            content: templateViewContent,
            draft: state.editingDraft,
            activeEditors: state.editorContext.currentActiveEditors,
            isShowAd: viewModel.showsAd,
            actions: templateViewActions,
            profileIcon: { storagePath, diameter in
                ProfileImageLoader(storagePath: storagePath, diameter: diameter) { image in
                    ProfileIcon(image: image, diameter: diameter)
                }
            }
        )
        .navigationDestination(isPresented: isPresentedDetail) {
            if let detail = state.detail {
                HouseworkTemplateItemDetailScreen(
                    detail: detail,
                    onTapEdit: { viewModel.send(.detailEditTapped) },
                    onTapDelete: { viewModel.send(.detailDeleteTapped) }
                )
            }
        }
    }

    func tutorialView(step: HouseworkTemplateTutorialStep) -> some View {
        HouseworkTemplateTutorialView(
            step: step,
            steps: tutorialStore.steps,
            onTapNext: {
                Task {
                    await tutorialStore.next(from: step)
                }
            },
            onTapBack: {
                tutorialStore.back(from: step)
            },
            onTapClose: {
                Task {
                    await tutorialStore.close()
                }
            }
        )
    }

}

// MARK: - 表示内容

private extension HouseworkTemplateScreen {

    var state: HouseworkTemplateViewModel.State {
        viewModel.state
    }

    var context: HouseworkTemplateViewModel.Context {
        .init(account: account, members: members, isPremium: subscriptionStore.isPremium, isAdsEnabled: isAdsEnabled)
    }

    var templateViewContent: HouseworkTemplateViewContent {
        switch viewModel.content {
        case let .loadFailed(error):
            .loadFailed(error)

        case let .editing(hasUnsavedChanges):
            .editing(hasUnsavedChanges: hasUnsavedChanges)

        case .empty:
            .empty
        }
    }

    var templateViewActions: HouseworkTemplateViewActions {
        .init(
            onRetry: { viewModel.send(.retryTapped) },
            onTapItem: { viewModel.send(.itemTapped($0.id)) },
            onTapEdit: { viewModel.send(.editTapped($0.id)) },
            onTapDelete: { itemId, day in viewModel.send(.deleteTapped(itemId, day: day)) },
            onDropItem: { itemId, day in viewModel.send(.itemDropped(itemId, day: day)) },
            onTapAdd: { viewModel.send(.addTapped) },
            onTapReset: { viewModel.send(.resetTapped) },
            onTapSave: { viewModel.send(.saveTapped) },
            onTapCreateTemplate: { viewModel.send(.createTemplateTapped) },
            onTapClose: { viewModel.send(.closeTapped) },
            onTapRemoveAdsLink: { viewModel.send(.removeAdsTapped) }
        )
    }

    /// 家事の追加・編集モーダル。下へスワイプして閉じたことはActionで送る
    var itemEdit: Binding<HouseworkTemplateItemEditViewModel?> {
        .init(
            get: { viewModel.itemEdit },
            set: { newValue in
                if newValue == nil {
                    viewModel.send(.itemEditDismissed)
                }
            }
        )
    }

    var isPresentedDetail: Binding<Bool> {
        dismissBinding(isPresented: state.detail != nil, onDismiss: .detailDismissed)
    }

    var isPresentedConflictAlert: Binding<Bool> {
        dismissBinding(isPresented: state.isPresentedConflictAlert, onDismiss: .conflictAlertDismissed)
    }

    var isPresentedCloseConfirm: Binding<Bool> {
        dismissBinding(isPresented: state.isPresentedCloseConfirm, onDismiss: .closeConfirmDismissed)
    }

    var isPresentedResetConfirm: Binding<Bool> {
        dismissBinding(isPresented: state.isPresentedResetConfirm, onDismiss: .resetConfirmDismissed)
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
    func dismissBinding(isPresented: Bool, onDismiss: HouseworkTemplateViewModel.Action) -> Binding<Bool> {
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

// MARK: - プレゼンテーションロジック

private extension HouseworkTemplateScreen {

    /// チュートリアルを出せるかを決める読み込みの状態。変わるたびに出せるかを判断し直す
    var tutorialPrerequisiteLoadStates: [ListenerLoadState] {
        [houseworkTemplateListStore.loadState, viewModel.editingLoadState]
    }

    /// テンプレートの有無が分かってから、チュートリアルを出す
    /// - Note: 作成済みなら作成のステップは要らないので除く。
    ///         読み込みが終わるまでは`selectedTemplateId`がnilでも「テンプレートが無い」とは限らないため待つ。
    ///         作成済みなら編集の準備が済むまで待つ。準備に失敗するとエラーの表示に切り替わり、
    ///         その上でチュートリアルを最後まで見ると、使えない画面のまま見たことになってしまうため
    func startTutorialIfNeeded() async {
        guard houseworkTemplateListStore.loadState == .loaded else { return }

        let hasTemplate = houseworkTemplateListStore.selectedTemplateId != nil
        guard !hasTemplate || viewModel.editingLoadState == .loaded else { return }

        await tutorialStore.startIfNeeded(skipping: hasTemplate ? [.create] : [])
    }

    /// 編集しているメンバーのスナップショットに変化が無くても、経過時間で編集者バッジを見直す
    /// （相手のアプリがクラッシュ等でpresence更新が止まった場合、Firestore側のTTL削除（最大24時間）を待たずに表示から外すため）
    func observeEditorExpiry() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(30))
            guard !Task.isCancelled else { return }
            viewModel.send(.timeElapsed)
        }
    }

}

// MARK: - 組み立て

/// Environmentの値と依存から`HouseworkTemplateViewModel`を作って、画面に渡す
private struct HouseworkTemplateScreenLoader: View {

    @Environment(\.loginContext.account) var account
    @Environment(HouseworkTemplateListStore.self) var houseworkTemplateListStore
    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(\.isAdsEnabled) var isAdsEnabled
    @Environment(\.cohabitantMembers) var members

    var body: some View {
        DependenciesInjectLayer {
            HouseworkTemplateScreen(
                viewModel: .init(
                    context: .init(
                        account: account,
                        members: members,
                        isPremium: subscriptionStore.isPremium,
                        isAdsEnabled: isAdsEnabled
                    ),
                    houseworkTemplateListStore: houseworkTemplateListStore,
                    houseworkTemplateClient: $0.houseworkTemplateClient,
                    analyticsClient: $0.analyticsClient,
                    now: { Date() },
                    makeId: { UUID().uuidString }
                ),
                tutorialStore: .init(stateClient: $0.screenTutorialStateClient, analyticsClient: $0.analyticsClient)
            )
        }
    }

}
