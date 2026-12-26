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
/// Storeの購読・家事の操作・シートの表示・画面遷移を受け持ち、見た目は`HouseworkBoardView`に任せる。
public struct HouseworkBoardScreen: View {

    @Environment(\.calendar) var calendar
    @Environment(\.now) var now
    @Environment(\.routeResolver) var router
    @Environment(\.houseworkTemplateContext) var templateContext
    @Environment(\.houseworkStoragePolicy) var storagePolicy
    @Environment(\.appDependencies.houseworkManager) var houseworkManager
    @Environment(\.loginContext) var loginContext
    @Environment(\.cohabitantMembers) var members
    @Environment(CohabitantStore.self) var cohabitantStore
    @Environment(PendingRouteStore.self) var pendingRouteStore

    @State var houseworkBoardList: HouseworkBoardList = .init(items: [])
    @State var dateList = HouseworkDateList()
    @State var navigationPath = AppNavigationPath<HouseworkBoardRoute>()
    @State var selectedHouseworkState = HouseworkState.incomplete
    @State var isPresentingAddHouseworkView = false
    @State var isShowHouseworkTemplate = false
    @State var isShowPaywall = false
    @State var isPresentingDatePicker = false
    /// カレンダーからPaywallを開く操作。カレンダーを閉じきってからPaywallを出す
    @State var hasPendingDatePickerPaywall = false
    /// Paywallを開いた起点。閉じたときのログに使う
    @State var paywallStep = PaywallAnalyticsStep.boardStorageLimit
    @State var isSelecting = false
    /// 複数選択モードで選択中の家事のID
    @State var selectedHouseworkIDs: Set<String> = []
    /// クイックアクションの「完了にする」で、担当者を選ぶハーフモーダルを出している家事
    @State var completingItem: HouseworkBoardItem?
    /// クイックアクションの「ありがとう」で、メッセージを入力するハーフモーダルを出している家事
    @State var thankingItem: HouseworkBoardItem?
    /// クイックアクションの「手伝った人を追加」で、担当者を選ぶハーフモーダルを出している家事
    @State var addingHelperItem: HouseworkBoardItem?
    /// クイックアクションの「明日にまわす」「今日にまわす」で、確認のアラートを出している家事
    @State var postponeConfirmation: HouseworkPostponeConfirmation?
    /// 初めてありがとうを伝えた回数。増えるたびにありがとうの演出を出す
    @State var thanksFeedbackCount = 0
    /// ハーフモーダルで初めてありがとうを伝え、モーダルが閉じきるのを待って演出を出す
    @State var hasPendingThanksFeedback = false
    /// まとめて完了にできたときの、ほめっとがほめる内容。入ると演出を出す
    @State var bulkCompletionPraise: HometteCompletionPraise?

    @LoadingState var loadingState
    @CommonError var commonError

    let houseworkListStore: HouseworkListStore?
    let houseworkTemplateListStore: HouseworkTemplateListStore?

    public static func make(
        houseworkListStore: HouseworkListStore?,
        houseworkTemplateListStore: HouseworkTemplateListStore?
    ) -> some View {
        HouseworkBoardScreen(
            houseworkListStore: houseworkListStore,
            houseworkTemplateListStore: houseworkTemplateListStore
        )
    }

    public var body: some View {
        if let houseworkListStore {
            openingPendingRoute(board(houseworkListStore: houseworkListStore), store: houseworkListStore)
                .environment(houseworkListStore)
                .environment(houseworkTemplateListStore)
                .onAppear {
                    withAnimation {
                        onAppeare(with: houseworkListStore)
                    }
                }
                // 繰り返しを設定した登録やテンプレートの編集は家事の購読には現れないため、テンプレートの変化でも組み直す
                .onChange(of: templateContext) {
                    withAnimation {
                        updateHouseboardList(with: houseworkListStore)
                    }
                }
                // 通知から開くと、ダッシュボードを表示しないまま家事タブに着地するため、こちらでも購読を始める
                .task {
                    await startObserving()
                }
                // プランが確定・変化したタイミングで日付リストの選択可能範囲を組み直す
                .task(id: storagePolicy) {
                    rebuildDateList()
                }
                // リアルタイムリスナーの期間（前後数日）より前の日を選んだときも、操作や同居人の変更が画面に届くようにする
                .task(id: dateList.selectedDate) {
                    await houseworkManager.focus(on: dateList.selectedDate, calendar: calendar)
                }
        } else {
            // TODO: グループ登録前は利用できない旨の空表示を出す
            ContentUnavailableView(
                .localized("グループの登録または参加を行うと、家事の管理ができるようになります。"),
                systemImage: ""
            )
        }
    }

}

// MARK: - UI定義

private extension HouseworkBoardScreen {

    func board(houseworkListStore: HouseworkListStore) -> some View {
        boardNavigation(houseworkListStore: houseworkListStore)
            .sheet(isPresented: $isPresentingAddHouseworkView) {
                RegisterHouseworkScreen(
                    dailyHouseworkList: .makeInitialValue(
                        selectedDate: dateList.selectedDate,
                        items: [],
                        calendar: calendar
                    ),
                    step: .board
                )
            }
            // TabViewのページの中や、空表示と切り替わる一覧に置くと、完了にした家事が一覧から消えたときに
            // シートを出しているビューごと作り直され、閉じたシートがもう一度出てしまうため、ボード全体に置く
            .sheet(item: $completingItem) { item in
                HouseworkCompleteSheet(item: item, step: .board)
            }
            // モーダルの上ではなく、閉じた後のボードに演出を出す。モーダルを閉じるのを演出で待たせないため
            .sheet(item: $thankingItem, onDismiss: dismissedThanksView) { item in
                HouseworkThanksScreen(item: item) {
                    hasPendingThanksFeedback = true
                }
            }
            .sheet(item: $addingHelperItem) { item in
                HouseworkAddHelperSheet(item: item, step: .board)
            }
            // シートの上にPaywallを重ねられないため、閉じきってから出す
            .sheet(isPresented: $isPresentingDatePicker, onDismiss: dismissedDatePicker) {
                datePicker()
            }
            .fullScreenCoverOnIOS(isPresented: $isShowHouseworkTemplate) {
                router.resolve(.houseworkTemplate)
            }
            .fullScreenCoverOnIOS(
                isPresented: $isShowPaywall,
                content: { router.resolve(.paywall(step: paywallStep)) }
            )
            .onChange(of: houseworkListStore.items) {
                withAnimation {
                    updateHouseboardList(with: houseworkListStore)
                }
                openPendingRoute(store: houseworkListStore)
            }
            .onChange(of: dateList.selectedDate) {
                withAnimation {
                    updateHouseboardList(with: houseworkListStore)
                }
            }
            .thanksFeedback(trigger: thanksFeedbackCount)
            // まとめて完了は完了のハーフモーダルを通らないため、ボードに重ねてほめる
            .completionPraise($bulkCompletionPraise)
            .houseworkPostponeConfirmation(
                $postponeConfirmation,
                step: .board,
                onError: { commonError = .init(error: $0) }
            )
            .commonError(content: $commonError)
            .fullScreenLoadingIndicator(loadingState)
            .trackScreenView(.houseworkBoard)
    }

    func boardNavigation(houseworkListStore: HouseworkListStore) -> some View {
        NavigationStack(path: $navigationPath.path) {
            HouseworkBoardView(
                dateList: $dateList,
                selectedHouseworkState: $selectedHouseworkState,
                isSelecting: $isSelecting,
                selectedHouseworkIDs: $selectedHouseworkIDs,
                houseworkBoardList: houseworkBoardList,
                members: members,
                profileIcon: { storagePath, diameter in
                    ProfileImageLoader(storagePath: storagePath, diameter: diameter) { image in
                        ProfileIcon(image: image, diameter: diameter)
                    }
                },
                ownUserId: loginContext.account.id,
                loadFailure: loadFailure(of: houseworkListStore),
                pastIncompleteDates: PastIncompleteHouseworkList.make(
                    storedAllItems: houseworkListStore.items,
                    now: now,
                    calendar: calendar
                ).dates,
                onTapRetry: {
                    loadingState.task {
                        await retry()
                    }
                },
                onTapAdd: { isPresentingAddHouseworkView = true },
                onTapItem: { navigationPath.push(.houseworkDetail($0)) },
                onTapComplete: { completingItem = $0 },
                onTapThanks: { item in
                    Task {
                        await sendThanks(to: item, store: houseworkListStore)
                    }
                },
                onTapYearMonth: { isPresentingDatePicker = true },
                onTapStorageLimit: { showPaywall(from: .boardStorageLimit) },
                onTapHouseworkTemplate: { isShowHouseworkTemplate = true },
                onTapBulkAction: { performBulk($0, store: houseworkListStore) },
                rowMenu: { item in
                    HouseworkQuickActionMenuComponent(
                        item: item,
                        step: .board,
                        canAddHelper: item.canAddHelper(members: members),
                        onSelectComplete: { completingItem = item },
                        onSelectThanks: { thankingItem = item },
                        onSelectAddHelper: { addingHelperItem = item },
                        onRequestPostponeConfirmation: { postponeConfirmation = $0 },
                        onError: { commonError = .init(error: $0) }
                    )
                }
            )
            .navigationDestination(for: HouseworkBoardRoute.self) { route in
                navigationHandler(route)
            }
        }
        // pushした画面にも届くよう、NavigationStackの外から渡す
        .environment(\.houseworkBoardNavigationPath, navigationPath)
    }

    @ViewBuilder
    func navigationHandler(_ route: HouseworkBoardRoute) -> some View {
        switch route {
        case let .houseworkDetail(item):
            HouseworkDetailScreen.make(item: item)
        }
    }

}

// MARK: - プレゼンテーションロジック

private extension HouseworkBoardScreen {

    func onAppeare(with store: HouseworkListStore) {
        updateHouseboardList(with: store)
    }

    /// 家事の購読が失敗している場合に、エラー表示に使う内容を返す
    func loadFailure(of store: HouseworkListStore) -> DomainError? {
        guard case let .failed(error) = store.loadState else { return nil }
        return error
    }

    /// 家事とメンバーの購読を始める
    /// - Note: ダッシュボードの表示時にも同じ購読を始めている。どちらも購読中なら何もしないため、
    ///         両方のタブを表示しても購読は重複しない
    func startObserving() async {
        guard let cohabitantId = loginContext.cohabitantId else { return }
        await cohabitantStore.addSnapshotListenerIfNeeded(cohabitantId, ownId: loginContext.account.id)
        await houseworkManager.setupObserver(
            currentTime: now,
            cohabitantId: cohabitantId,
            calendar: calendar,
            storagePolicy: storagePolicy
        )
    }

    /// 家事の購読をやり直す
    /// - Note: `HouseworkManager`のリスナーは失敗時に購読が止まるため、リスナーを張り直す
    ///         `setupObserver`の再実行で復帰させる。
    func retry() async {
        guard let cohabitantId = loginContext.cohabitantId else { return }
        await houseworkManager.setupObserver(
            currentTime: now,
            cohabitantId: cohabitantId,
            calendar: calendar,
            storagePolicy: storagePolicy
        )
    }

    func rebuildDateList() {
        dateList = .init(
            anchorDate: now,
            selectedDate: dateList.selectedDate,
            calendar: calendar,
            storagePolicy: storagePolicy
        )
    }

    func updateHouseboardList(with store: HouseworkListStore) {
        let selectedDate = dateList.selectedDate
        houseworkBoardList = .init(
            dailyList: store.items.value,
            selectedDateTemplate: templateContext.templateOfDay(by: selectedDate, calendar: calendar),
            selectedDate: dateList.selectedDate,
            calendar: calendar,
            uuidGenerator: { UUID() }
        )
    }

    /// ハートのタップでは、メッセージを書かずにありがとうだけを伝える（コメントがないので通知は送らない）
    func sendThanks(to item: HouseworkBoardItem, store: HouseworkListStore) async {
        guard let cohabitantId = loginContext.cohabitantId else { return }

        do {
            let isFirstThanks = try await store.perform(
                .sendThanks,
                on: item,
                account: loginContext.account,
                cohabitantId: cohabitantId,
                step: .board
            )
            if isFirstThanks {
                thanksFeedbackCount += 1
            }
        } catch {
            commonError = .init(error: error)
        }
    }

    /// 一括操作を実行する
    ///
    /// 実行は確定の操作なので、対象を確定したらすぐに選択モードを抜け、書き込みの完了は待たない。
    /// 書き込みはサーバーが受け付けるまで戻らず、通信が遅いと一覧は更新済みなのに選択が残り、オフラインでは抜けられなくなるため。
    /// まとめて書き込むので失敗したときは全件が反映されておらず、エラーを見たユーザーは選び直せばよい。
    func performBulk(_ action: HouseworkQuickAction, store: HouseworkListStore) {
        guard let cohabitantId = loginContext.cohabitantId else { return }

        let selection = HouseworkSelection(
            items: houseworkBoardList.items(matching: selectedHouseworkState),
            selectedIDs: selectedHouseworkIDs,
            ownUserId: loginContext.account.id
        )
        let targets = selection.targets(for: action)
        withAnimation {
            isSelecting = false
        }
        Task {
            do {
                let hasSentFirstThanks = try await store.performBulk(
                    action,
                    on: targets,
                    account: loginContext.account,
                    cohabitantId: cohabitantId,
                    step: .board
                )
                // 何件伝えても演出は1回だけにする
                if hasSentFirstThanks {
                    thanksFeedbackCount += 1
                }
                if action == .complete {
                    bulkCompletionPraise = .init(
                        completedCount: targets.count,
                        point: targets.reduce(0) { $0 + $1.originalItem.point }
                    )
                }
            } catch {
                commonError = .init(error: error)
            }
        }
    }

    func dismissedThanksView() {
        guard hasPendingThanksFeedback else { return }
        hasPendingThanksFeedback = false
        thanksFeedbackCount += 1
    }

    func dismissedDatePicker() {
        guard hasPendingDatePickerPaywall else { return }
        hasPendingDatePickerPaywall = false
        showPaywall(from: .boardDatePicker)
    }

    func showPaywall(from step: PaywallAnalyticsStep) {
        paywallStep = step
        isShowPaywall = true
    }

}
