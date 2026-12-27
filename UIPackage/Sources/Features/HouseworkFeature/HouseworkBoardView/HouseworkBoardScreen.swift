//
//  HouseworkBoardScreen.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/05/09.
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// 家事ボードの画面
///
/// 日付・タブ・複数選択・シートの状態と家事の操作は`HouseworkBoardViewModel`が持つ（doc/adr/0072）。
/// ここではViewModelの状態からシート・画面遷移を出し、見た目は`HouseworkBoardView`に任せる。
public struct HouseworkBoardScreen: View {

    @Environment(\.calendar) var calendar
    @Environment(\.now) var now
    @Environment(\.routeResolver) var router
    @Environment(\.houseworkTemplateContext) var templateContext
    @Environment(\.houseworkStoragePolicy) var storagePolicy
    @Environment(\.loginContext.account) var account
    @Environment(\.cohabitantMembers) var members
    @Environment(PendingRouteStore.self) var pendingRouteStore

    @State var viewModel: HouseworkBoardViewModel
    /// まとめて完了にできたときの、ほめっとがほめる内容。入ると演出を出す
    @State var bulkCompletionPraise: HometteCompletionPraise?

    let houseworkTemplateListStore: HouseworkTemplateListStore?

    public static func make(
        houseworkListStore: HouseworkListStore?,
        houseworkTemplateListStore: HouseworkTemplateListStore?
    ) -> some View {
        HouseworkBoardLoader(
            houseworkListStore: houseworkListStore,
            houseworkTemplateListStore: houseworkTemplateListStore
        )
    }

    public var body: some View {
        presentingModals(boardNavigation())
            .onChange(of: context) { _, context in
                viewModel.send(.contextChanged(context))
            }
            // 起動直後は家事・テンプレートがまだ読み込まれていないため、届くまでViewModelが待って開く
            .onChange(of: pendingRouteStore.pendingRoute, initial: true) {
                viewModel.send(.pendingRouteChanged)
            }
            // 通知から開くと、ダッシュボードを表示しないまま家事タブに着地するため、こちらでも購読を始める
            .task {
                viewModel.send(.appeared)
            }
            .onChange(of: viewModel.state.bulkCompletionCount) {
                guard let completion = viewModel.state.lastBulkCompletion else { return }
                bulkCompletionPraise = .init(completedCount: completion.completedCount, point: completion.point)
            }
            .thanksFeedback(trigger: viewModel.state.thanksFeedbackCount)
            // まとめて完了は完了のハーフモーダルを通らないため、ボードに重ねてほめる
            .completionPraise($bulkCompletionPraise)
            .houseworkPostponeConfirmation(
                viewModel.quickActions.state.postponeConfirmation,
                onConfirm: { viewModel.quickActions.send(.postponeConfirmed($0)) },
                onDismiss: { viewModel.quickActions.send(.postponeConfirmationDismissed) }
            )
            .commonError(content: errorContent)
            .fullScreenLoadingIndicator(isLoading: viewModel.state.isReloading)
            .trackScreenView(.houseworkBoard)
    }

}

// MARK: - UI定義

private extension HouseworkBoardScreen {

    func boardNavigation() -> some View {
        NavigationStack(path: navigationPath) {
            HouseworkBoardView(
                dateList: dateList,
                selectedHouseworkState: selectedHouseworkState,
                isSelecting: isSelecting,
                selectedHouseworkIDs: selectedHouseworkIDs,
                houseworkBoardList: viewModel.boardList,
                members: members,
                profileIcon: { storagePath, diameter in
                    ProfileImageLoader(storagePath: storagePath, diameter: diameter) { image in
                        ProfileIcon(image: image, diameter: diameter)
                    }
                },
                ownUserId: account.id,
                loadFailure: viewModel.loadFailure,
                pastIncompleteDates: viewModel.pastIncompleteDates,
                canRequest: viewModel.selection.canRequest,
                onTapRetry: { viewModel.send(.retryTapped) },
                onTapAdd: { viewModel.send(.addTapped) },
                onTapItem: { viewModel.send(.itemTapped(id: $0.id)) },
                onTapComplete: { viewModel.send(.completeTapped(id: $0.id)) },
                onTapThanks: { viewModel.send(.thanksTapped(id: $0.id)) },
                onTapYearMonth: { viewModel.send(.yearMonthTapped) },
                onTapStorageLimit: { viewModel.send(.storageLimitTapped) },
                onTapHouseworkTemplate: { viewModel.send(.houseworkTemplateTapped) },
                onTapBulkAction: { action in
                    withAnimation {
                        viewModel.send(.bulkActionTapped(action))
                    }
                },
                rowMenu: { item in
                    HouseworkQuickActionMenuContent(actions: viewModel.menuActions(for: item)) {
                        viewModel.send(.menuActionSelected($0, id: item.id))
                    }
                }
            )
            .animation(.default, value: viewModel.boardList)
            .navigationDestination(for: HouseworkBoardRoute.self) { route in
                switch route {
                case let .houseworkDetail(item):
                    HouseworkDetailScreen.make(item: item)
                }
            }
        }
    }

}

// MARK: - ViewModelにつなぐ値

extension HouseworkBoardScreen {

    /// ボードを組み立て、書き込むのに使う、画面の外から決まる値
    var context: HouseworkBoardViewModel.Context {
        .init(
            now: now,
            account: account,
            members: members,
            templateContext: templateContext,
            storagePolicy: storagePolicy,
            isTemplateLoading: houseworkTemplateListStore?.loadState == .loading
        )
    }

    var dateList: Binding<HouseworkDateList> {
        .init(
            get: { viewModel.state.dateList },
            set: { newValue in
                withAnimation {
                    viewModel.send(.dateSelected(newValue.selectedDate))
                }
            }
        )
    }

    var selectedHouseworkState: Binding<HouseworkState> {
        .init(
            get: { viewModel.state.selectedState },
            set: { newValue in
                withAnimation {
                    viewModel.send(.stateSelected(newValue))
                }
            }
        )
    }

    var isSelecting: Binding<Bool> {
        .init(
            get: { viewModel.state.isSelecting },
            set: { newValue in
                withAnimation {
                    viewModel.send(.selectingChanged(newValue))
                }
            }
        )
    }

    var selectedHouseworkIDs: Binding<Set<String>> {
        .init(
            get: { viewModel.state.selectedIds },
            set: { viewModel.send(.selectionChanged($0)) }
        )
    }

    /// pushで開いている家事詳細。戻ったこともViewModelへ伝える
    var navigationPath: Binding<[HouseworkBoardRoute]> {
        .init(
            get: { viewModel.state.detailPath.map { .houseworkDetail($0) } },
            set: { newValue in
                viewModel.send(.detailPathChanged(newValue.map { route in
                    switch route {
                    case let .houseworkDetail(item): item
                    }
                }))
            }
        )
    }

    /// ボードと行のクイックアクションのどちらで起きたエラーも、同じアラートで出す
    var errorContent: Binding<DomainErrorAlertContent> {
        let error = viewModel.state.error ?? viewModel.quickActions.state.error
        return .init(
            get: { .init(isPresenting: error != nil, error: error) },
            set: { newValue in
                guard !newValue.isPresenting else { return }
                if viewModel.state.error != nil {
                    viewModel.send(.errorDismissed)
                } else {
                    viewModel.quickActions.send(.errorDismissed)
                }
            }
        )
    }

}

/// 環境の値から`HouseworkBoardViewModel`を作って、`HouseworkBoardScreen`に渡す
private struct HouseworkBoardLoader: View {

    @Environment(\.calendar) var calendar
    @Environment(\.now) var now
    @Environment(\.houseworkTemplateContext) var templateContext
    @Environment(\.houseworkStoragePolicy) var storagePolicy
    @Environment(\.appDependencies.houseworkManager) var houseworkManager
    @Environment(\.loginContext) var loginContext
    @Environment(\.cohabitantMembers) var members
    @Environment(CohabitantStore.self) var cohabitantStore
    @Environment(PendingRouteStore.self) var pendingRouteStore

    let houseworkListStore: HouseworkListStore?
    let houseworkTemplateListStore: HouseworkTemplateListStore?

    var body: some View {
        if let houseworkListStore {
            HouseworkBoardScreen(
                viewModel: .init(
                    context: .init(
                        now: now,
                        account: loginContext.account,
                        members: members,
                        templateContext: templateContext,
                        storagePolicy: storagePolicy,
                        isTemplateLoading: houseworkTemplateListStore?.loadState == .loading
                    ),
                    houseworkListStore: houseworkListStore,
                    pendingRouteStore: pendingRouteStore,
                    subscription: subscription,
                    calendar: calendar,
                    tasks: TaskTracker()
                ),
                houseworkTemplateListStore: houseworkTemplateListStore
            )
            // グループが変わるとAppTabViewがStoreを作り直す（家事テンプレートのStoreも同時に）。
            // ViewModelは@Stateで最初のStoreを持ち続けるため、Storeが変わったら画面ごと作り直す
            .id(ObjectIdentifier(houseworkListStore))
            // pushした家事詳細やシートからも使うため、画面の外から渡す
            .environment(houseworkListStore)
            .environment(houseworkTemplateListStore)
        } else {
            // TODO: グループ登録前は利用できない旨の空表示を出す
            ContentUnavailableView(
                .localized("グループの登録または参加を行うと、家事の管理ができるようになります。"),
                systemImage: ""
            )
        }
    }

    /// 家事とメンバーの購読
    /// - Note: ダッシュボードの表示時にも同じ購読を始めている。どちらも購読中なら何もしないため、
    ///         両方のタブを表示しても購読は重複しない
    var subscription: HouseworkBoardSubscription {
        let calendar = calendar
        return .init(
            start: { [houseworkManager, cohabitantStore] context in
                guard let cohabitantId = context.account.cohabitantId else { return }
                await cohabitantStore.addSnapshotListenerIfNeeded(cohabitantId, ownId: context.account.id)
                await houseworkManager.setupObserver(
                    currentTime: context.now,
                    cohabitantId: cohabitantId,
                    calendar: calendar,
                    storagePolicy: context.storagePolicy
                )
            },
            // `HouseworkManager`のリスナーは失敗時に購読が止まるため、`setupObserver`をやり直して張り直す
            restart: { [houseworkManager] context in
                guard let cohabitantId = context.account.cohabitantId else { return }
                await houseworkManager.setupObserver(
                    currentTime: context.now,
                    cohabitantId: cohabitantId,
                    calendar: calendar,
                    storagePolicy: context.storagePolicy
                )
            },
            focus: { [houseworkManager] date in
                await houseworkManager.focus(on: date, calendar: calendar)
            }
        )
    }

}
