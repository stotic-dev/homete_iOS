//
//  RegisterHouseworkScreen.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/09/07.
//

import FrequentHouseworkFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeResources
import HometeUI
import HouseworkFeatureUI
import HouseworkMemoFeature
import SwiftUI

/// 家事の登録シート
///
/// 状態と操作は`RegisterHouseworkViewModel`が持ち（doc/adr/0072）、ここではシート・アラートの表示と、
/// 初めて開いたときのチュートリアルをつなぐ。見た目は`RegisterHouseworkView`に任せる。
public struct RegisterHouseworkScreen: View {

    @Environment(\.dismiss) var dismiss
    @Environment(HouseworkListStore.self) var houseworkListStore
    /// 同居人グループに未所属などで用意されていない場合は`nil`
    @Environment(HouseworkTemplateListStore.self) var houseworkTemplateListStore: HouseworkTemplateListStore?
    @Environment(FrequentHouseworkStore.self) var frequentHouseworkStore: FrequentHouseworkStore?
    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(\.frequentHouseworkContext) var frequentHouseworkContext
    @Environment(\.appDependencies.houseworkEntryHistoryClient) var houseworkEntryHistoryClient
    @Environment(\.loginContext.account) var account
    @Environment(\.cohabitantMembers) var members
    @Environment(\.calendar) var calendar
    @Environment(\.now) var now

    let dailyHouseworkList: DailyHouseworkList
    let step: HouseworkAnalyticsStep

    public static func make(dailyHouseworkList: DailyHouseworkList, step: HouseworkAnalyticsStep) -> some View {
        RegisterHouseworkScreen(dailyHouseworkList: dailyHouseworkList, step: step)
    }

    public var body: some View {
        RegisterHouseworkScreenContent(viewModel: .init(
            dailyHouseworkList: dailyHouseworkList,
            step: step,
            context: context,
            dependencies: .init(
                houseworkListStore: houseworkListStore,
                houseworkTemplateListStore: houseworkTemplateListStore,
                frequentHouseworkStore: frequentHouseworkStore,
                houseworkEntryHistoryClient: houseworkEntryHistoryClient,
                loadImages: { try await HouseworkImageUpload.loadForUpload($0) }
            ),
            calendar: calendar,
            makeId: { UUID().uuidString },
            now: { [now] in now },
            makeMemoItemId: { UUID().uuidString },
            onFinish: { [dismiss] _ in dismiss() }
        ))
    }

}

// MARK: - 表示内容

private extension RegisterHouseworkScreen {

    /// 画面の外から決まる値
    var context: RegisterHouseworkViewModel.Context {
        .make(
            account: account,
            frequentHouseworkContext: frequentHouseworkContext,
            isPremium: subscriptionStore.isPremium,
            houseworkTemplateListStore: houseworkTemplateListStore,
            members: members
        )
    }

}

private extension RegisterHouseworkViewModel.Context {

    /// - Note: テンプレートの読み込み中・読み込み失敗時は、既存のテンプレートの有無が分からず重複して作成しかねないので繰り返しを設定させない
    @MainActor
    static func make(
        account: Account,
        frequentHouseworkContext: FrequentHouseworkContext,
        isPremium: Bool,
        houseworkTemplateListStore: HouseworkTemplateListStore?,
        members: CohabitantMemberList
    ) -> Self {
        .init(
            account: account,
            frequentHouseworkContext: frequentHouseworkContext,
            isPremium: isPremium,
            canSetRecurrence: houseworkTemplateListStore?.loadState == .loaded,
            members: members
        )
    }

}

/// ViewModelを持ち、シート・アラート・チュートリアルを出す
private struct RegisterHouseworkScreenContent: View {

    @Environment(HouseworkTemplateListStore.self) var houseworkTemplateListStore: HouseworkTemplateListStore?
    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(\.frequentHouseworkContext) var frequentHouseworkContext
    @Environment(\.appDependencies.analyticsClient) var analyticsClient
    @Environment(\.appDependencies.screenTutorialStateClient) var screenTutorialStateClient
    @Environment(\.loginContext.account) var account
    @Environment(\.cohabitantMembers) var members
    @Environment(\.routeResolver) var router

    @State var viewModel: RegisterHouseworkViewModel
    /// 初めて開いたときに出すチュートリアル。Environmentの依存から作るため、表示されてから用意する
    @State var tutorialStore: ScreenTutorialStore<RegisterHouseworkTutorialStep>?

    var body: some View {
        RegisterHouseworkView(
            draft: viewModel.state.draft,
            input: .init(
                get: { viewModel.state.draft.input },
                set: { viewModel.send(.inputChanged($0)) }
            ),
            selectedTab: selectedTab,
            frequentHouseworkContext: viewModel.context.frequentHouseworkContext,
            isPremium: viewModel.context.isPremium,
            canSetRecurrence: viewModel.context.canSetRecurrence,
            history: viewModel.state.history.items,
            isCameraAvailable: CameraPicker.isAvailable,
            tutorialStep: tutorialStep,
            requestCandidates: viewModel.requestCandidates,
            requesteeId: viewModel.state.requesteeId,
            actions: .init(
                onTapCancel: { viewModel.send(.cancelTapped) },
                onTapRegister: { viewModel.send(.registerTapped) },
                onTapQueue: { viewModel.send(.queueTapped) },
                onTapPendingEntries: { viewModel.send(.pendingEntriesTapped) },
                onTapManageFrequent: { viewModel.send(.manageFrequentTapped) },
                onTapFrequentItem: { viewModel.send(.frequentItemToggled($0)) },
                onTapHistory: { viewModel.send(.historyTapped($0)) },
                onTapSaveAsFrequentWhenLimitReached: { viewModel.send(.frequentLimitTapped) },
                onTapMemo: { viewModel.send(.memoTapped) },
                onTapAddImage: { viewModel.send(.addImageTapped($0)) },
                onTapImagePremium: { viewModel.send(.imagePremiumTapped) },
                onTapImage: { viewModel.send(.imageTapped($0)) },
                onSelectRequestee: { viewModel.send(.requesteeSelected($0)) }
            ),
            thumbnail: { image in
                HouseworkImageComponent(source: .pending(image), maxPixelSize: 300, contentMode: .fill)
            },
            tutorialCard: { tutorialCard() }
        )
        // チュートリアルの表示中は、カードのボタンで閉じてもらう
        .interactiveDismissDisabled(viewModel.state.draft.hasInput || tutorialStep != nil)
        .onChange(of: context) { _, context in
            viewModel.send(.contextChanged(context))
        }
        .onChange(of: tutorialStep) { _, newStep in
            onChangeTutorialStep(newStep)
        }
        .sheet(isPresented: isPresented(.pendingEntries)) {
            PendingEntriesSheet(
                entries: viewModel.pendingEntries,
                onTapRemove: { viewModel.send(.pendingEntryRemoved($0)) },
                onTapClose: { viewModel.send(.presentationDismissed(.pendingEntries)) }
            )
        }
        .houseworkMemoEditSheet(viewModel.memoEdit, onDismiss: { viewModel.send(.memoDismissed) })
        .houseworkImagePicker(source: imagePickSource, maxSelectionCount: viewModel.remainingImageCount) { originals in
            viewModel.send(.imagesPicked(originals))
        }
        .houseworkImageErrorAlert(imageError)
        .fullScreenCoverOnIOS(isPresented: isPresented(.imagePaywall)) {
            router.resolve(.paywall(step: .houseworkImage))
        }
        .confirmationDialog(
            .localized("この画像を外しますか？"),
            isPresented: isPresentedImageRemoveConfirmation,
            titleVisibility: .visible,
            presenting: removingImageId
        ) { imageId in
            Button(.localized("外す"), role: .destructive) {
                viewModel.send(.imageRemoveConfirmed(imageId))
            }
            Button(.localized("キャンセル"), role: .cancel) {}
        }
        .fullScreenCoverOnIOS(isPresented: isPresented(.frequentManagement)) {
            router.resolve(.frequentHouseworkManagement)
        }
        .fullScreenCoverOnIOS(
            isPresented: isPresented(.frequentLimitPaywall),
            content: { router.resolve(.paywall(step: .frequentHouseworkLimit)) }
        )
        .alert(.localized("入力した内容を破棄しますか？"), isPresented: isPresented(.discardConfirmation)) {
            Button(.localized("破棄する"), role: .destructive) {
                viewModel.send(.discardConfirmed)
            }
            Button(.localized("入力を続ける"), role: .cancel) {}
        }
        .alert(
            .localized("無料プランでは、いつもの家事を\(FrequentHouseworkLimitPolicy.freeLimit)件まで登録できます"),
            isPresented: isPresented(.frequentLimitAlert)
        ) {
            Button(.localized("プレミアムプランを見る")) {
                viewModel.send(.frequentLimitPaywallTapped)
            }
            Button(.localized("閉じる"), role: .cancel) {}
        } message: {
            Text("プレミアムプランにすると、件数を気にせず登録できます。", bundle: #bundle)
        }
        .alert(.localized("いつもの家事に保存できませんでした"), isPresented: isPresented(.frequentSaveFailureAlert)) {
            Button("OK") {
                viewModel.send(.frequentSaveFailureConfirmed)
            }
        } message: {
            Text("家事は登録できています。いつもの家事への保存は、管理画面からやり直せます。", bundle: #bundle)
        }
        .alert(
            .localized("お願いできませんでした"),
            isPresented: isPresentedRequestFailureAlert,
            presenting: requestFailureAlsoFrequentSaveFailed
        ) { alsoFrequentSaveFailed in
            Button("OK") {
                viewModel.send(.requestFailureConfirmed(alsoFrequentSaveFailed: alsoFrequentSaveFailed))
            }
        } message: { _ in
            Text("家事は登録できています。家事の詳細から、もう一度お願いしてください。", bundle: #bundle)
        }
        .commonError(content: errorContent)
        .fullScreenLoadingIndicator(isLoading: viewModel.state.isProcessing)
        .task {
            viewModel.send(.appeared)
        }
        .task {
            await startTutorialIfNeeded()
        }
        .trackScreenView(.houseworkRegister)
    }

}

// MARK: - 表示状態

private extension RegisterHouseworkScreenContent {

    var context: RegisterHouseworkViewModel.Context {
        .make(
            account: account,
            frequentHouseworkContext: frequentHouseworkContext,
            isPremium: subscriptionStore.isPremium,
            houseworkTemplateListStore: houseworkTemplateListStore,
            members: members
        )
    }

    var selectedTab: Binding<RegisterSourceTab> {
        .init(
            get: { viewModel.state.selectedTab == .frequent ? .frequent : .manual },
            set: { viewModel.send(.tabSelected($0 == .frequent ? .frequent : .manual)) }
        )
    }

    /// シート・アラート・全画面の表示状態。閉じたことをViewModelへ伝える
    func isPresented(_ presentation: RegisterHouseworkViewModel.Presentation) -> Binding<Bool> {
        .init(
            get: { viewModel.state.presentation == presentation },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.presentationDismissed(presentation))
                }
            }
        )
    }

    /// お願いできなかったことを伝えるアラートで、いつもの家事への保存にも失敗したか。アラートを出していなければ`nil`
    var requestFailureAlsoFrequentSaveFailed: Bool? {
        guard case let .requestFailureAlert(alsoFrequentSaveFailed) = viewModel.state.presentation else { return nil }
        return alsoFrequentSaveFailed
    }

    /// お願いできなかったことを伝えるアラートの表示状態。閉じたことをViewModelへ伝える
    var isPresentedRequestFailureAlert: Binding<Bool> {
        .init(
            get: { requestFailureAlsoFrequentSaveFailed != nil },
            set: { isPresented in
                if !isPresented, let presentation = viewModel.state.presentation,
                   case .requestFailureAlert = presentation {
                    viewModel.send(.presentationDismissed(presentation))
                }
            }
        )
    }

    var imagePickSource: Binding<HouseworkImagePickSource?> {
        .init(
            get: {
                guard case let .imagePicker(source) = viewModel.state.presentation else { return nil }
                return source
            },
            set: { newValue in
                if newValue == nil, case let .imagePicker(source) = viewModel.state.presentation {
                    viewModel.send(.presentationDismissed(.imagePicker(source)))
                }
            }
        )
    }

    /// 外す前の確認で確かめている、入力中の家事の画像
    var removingImageId: HouseworkImageUpload.ID? {
        guard case let .imageRemoveConfirmation(imageId) = viewModel.state.presentation else { return nil }
        return imageId
    }

    var isPresentedImageRemoveConfirmation: Binding<Bool> {
        .init(
            get: { removingImageId != nil },
            set: { isPresented in
                if !isPresented, let removingImageId {
                    viewModel.send(.presentationDismissed(.imageRemoveConfirmation(removingImageId)))
                }
            }
        )
    }

    var imageError: Binding<HouseworkImageError?> {
        .init(
            get: { viewModel.state.imageError },
            set: { newValue in
                if newValue == nil {
                    viewModel.send(.imageErrorDismissed)
                }
            }
        )
    }

    var errorContent: Binding<DomainErrorAlertContent> {
        .init(
            get: { viewModel.state.error.map { .init(isPresenting: true, error: $0) } ?? .initial },
            set: { content in
                if !content.isPresenting {
                    viewModel.send(.errorDismissed)
                }
            }
        )
    }

}

// MARK: - チュートリアル

private extension RegisterHouseworkScreenContent {

    var tutorialStep: RegisterHouseworkTutorialStep? {
        tutorialStore?.currentStep
    }

    @ViewBuilder
    func tutorialCard() -> some View {
        if let tutorialStore,
           let step = tutorialStore.currentStep {
            RegisterHouseworkTutorialCard(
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

    /// - Note: 無料プランでいつもの家事が上限に達していると、保存のスイッチの代わりにプランの案内が出て
    ///         説明どおりに操作できないため、いつもの家事に保存するステップを除く
    func startTutorialIfNeeded() async {
        let store = tutorialStore ?? ScreenTutorialStore(
            stateClient: screenTutorialStateClient,
            analyticsClient: analyticsClient
        )
        tutorialStore = store
        let isFrequentLimitReached = viewModel.limitPolicy.isLimitReached(
            currentCount: viewModel.context.frequentHouseworkContext.items.count
        )
        await store.startIfNeeded(skipping: isFrequentLimitReached ? [.saveAsFrequent] : [])
    }

    /// 「続けて入力する」と「いつもの家事に保存する」は「新しく入力」にしかないため、説明するときに切り替える
    func onChangeTutorialStep(_ step: RegisterHouseworkTutorialStep?) {
        switch step {
        case .queue, .saveAsFrequent:
            viewModel.send(.tabSelected(.manual))

        case .inputSource, nil:
            break
        }
    }

}
