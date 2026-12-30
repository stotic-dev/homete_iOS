//
//  HouseworkBoardViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 家事ボードの画面の状態と操作
///
/// iOSの`HouseworkBoardScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
/// 家事の一覧の正は`HouseworkListStore`で、`boardList`はその写しを選んだ日の分に絞ったもの。
/// 完了にするシート・お願いする人を選ぶシートと、行のクイックアクション（まわす前の確認を含む）は
/// 子のViewModel（`completion`・`request`・`quickActions`）として持つ。
/// 家事の登録・ありがとう・手伝った人の追加のシートと、家事詳細は、出すかどうか（`State.sheet`・`State.detailPath`）だけを持つ。
@MainActor
@Observable
public final class HouseworkBoardViewModel {

    public internal(set) var state: State
    public private(set) var context: Context {
        didSet {
            guard context != oldValue else { return }
            quickActions.send(.contextChanged(.init(
                account: context.account,
                now: context.now,
                templateContext: context.templateContext
            )))
        }
    }

    /// 選んだ日の家事
    public private(set) var boardList: HouseworkBoardList = .init(items: [])
    /// 出している、完了にするシート
    public private(set) var completion: HouseworkCompleteViewModel?
    /// 出している、お願いする人を選ぶシート（`HouseworkBoardViewModel+Request.swift`）
    public internal(set) var request: HouseworkRequestViewModel?
    /// 家事の行のクイックアクション
    public let quickActions: HouseworkQuickActionViewModel

    /// 副作用（`HouseworkBoardViewModel+Effects.swift`）からも使う
    @ObservationIgnored let houseworkListStore: HouseworkListStore
    @ObservationIgnored let pendingRouteStore: PendingRouteStore
    @ObservationIgnored let subscription: HouseworkBoardSubscription
    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored let tasks: TaskTracker

    /// - Parameters:
    ///   - pendingRouteStore: 通知・App Intentから開く画面。届いたら、開ける状態になるのを待って開く
    ///   - subscription: 家事とメンバーの購読。CLI・行動テストでは何もしない処理を渡す
    public init(
        context: Context,
        houseworkListStore: HouseworkListStore,
        pendingRouteStore: PendingRouteStore,
        subscription: HouseworkBoardSubscription,
        calendar: Calendar,
        tasks: TaskTracker
    ) {
        self.context = context
        state = State(dateList: .init(
            anchorDate: context.now,
            selectedDate: context.now,
            calendar: calendar,
            storagePolicy: context.storagePolicy
        ))
        quickActions = HouseworkQuickActionViewModel(
            context: .init(account: context.account, now: context.now, templateContext: context.templateContext),
            step: .board,
            houseworkListStore: houseworkListStore,
            calendar: calendar,
            tasks: tasks
        )
        self.houseworkListStore = houseworkListStore
        self.pendingRouteStore = pendingRouteStore
        self.subscription = subscription
        self.calendar = calendar
        self.tasks = tasks
        rebuildBoardList()
        observeStoredItems()
    }

    /// 家事の読み込みに失敗していれば、そのエラー
    public var loadFailure: DomainError? {
        guard case let .failed(error) = houseworkListStore.loadState else { return nil }
        return error
    }

    /// 日付の一覧で印を付ける、未完了の家事が残っている過去の日
    public var pastIncompleteDates: Set<Date> {
        PastIncompleteHouseworkList.make(
            storedAllItems: houseworkListStore.items,
            now: context.now,
            calendar: calendar
        ).dates
    }

    /// 表示しているタブと選んでいる家事から組み立てた、複数選択の判定
    public var selection: HouseworkSelection {
        let items = boardList.items(matching: state.selectedState)
        let selectedItems = items.filter { state.selectedIds.contains($0.id) }
        return .init(
            items: items,
            selectedIDs: state.selectedIds,
            ownUserId: context.account.id,
            // お願いする画面で選べる相手がいるときだけ並べる（1件だけ選んだときは、今お願いしている人を外して数える）
            canRequest: !HouseworkBoardItem.requestCandidates(for: selectedItems, members: context.members).isEmpty
        )
    }

    /// 家事の行のメニューに出す操作
    public func menuActions(for item: HouseworkBoardItem) -> [HouseworkQuickAction] {
        quickActions.menuActions(
            for: item,
            canAddHelper: item.canAddHelper(members: context.members),
            canRequest: !item.requestCandidates(members: context.members).isEmpty
        )
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

// MARK: - 状態の変更

extension HouseworkBoardViewModel {

    /// 状態の変更はここに集める。副作用の結果もここへ戻す
    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case .storedItemsChanged:
            rebuildBoardList()
            openPendingRoute()

        case .reloadFinished:
            state.isReloading = false

        case let .thanksFinished(result):
            thanksFinished(result)

        case let .bulkFinished(action, targets, result):
            bulkFinished(action, targets: targets, result)
        }
    }

    /// 日を選び、選んだ日の家事を組み立て直す。選べない日なら何もしない
    func selectDate(_ date: Date) {
        let selectedDate = state.dateList.selectedDate
        state.dateList.selectDate(date, calendar: calendar)
        guard state.dateList.selectedDate != selectedDate else { return }
        rebuildBoardList()
        focusSubscription(on: state.dateList.selectedDate)
    }

    /// 選んだ日の家事を組み立て直す
    func rebuildBoardList() {
        let selectedDate = state.dateList.selectedDate
        boardList = .init(
            dailyList: houseworkListStore.items.value,
            selectedDateTemplate: context.templateContext.templateOfDay(by: selectedDate, calendar: calendar),
            selectedDate: selectedDate,
            calendar: calendar
        )
    }

}

private extension HouseworkBoardViewModel {

    func handle(_ action: Action) {
        switch action {
        case .appeared:
            startSubscription()

        case let .contextChanged(context):
            contextChanged(context)

        case .dateSelected, .stateSelected, .selectingChanged, .selectionChanged, .bulkActionTapped:
            handleBoard(action)

        case .itemTapped, .detailPathChanged, .completeTapped, .thanksTapped, .menuActionSelected,
             .completionDismissed:
            handleItem(action)

        case .requestDismissed:
            requestDismissed()

        default:
            handlePresentation(action)
        }
    }

    func contextChanged(_ context: Context) {
        let oldValue = self.context
        self.context = context
        if context.storagePolicy != oldValue.storagePolicy {
            // プランが確定・変化したら、選べる日の範囲を組み直す
            let selectedDate = state.dateList.selectedDate
            state.dateList = .init(
                anchorDate: context.now,
                selectedDate: selectedDate,
                calendar: calendar,
                storagePolicy: context.storagePolicy
            )
            // 選べる範囲から外れた日は範囲の端に寄るので、購読する期間もその日に合わせる
            if state.dateList.selectedDate != selectedDate {
                focusSubscription(on: state.dateList.selectedDate)
            }
        }
        // 繰り返しを設定した登録やテンプレートの編集は家事の一覧には現れないため、テンプレートの変化でも組み直す
        if context.templateContext != oldValue.templateContext || context.storagePolicy != oldValue.storagePolicy {
            rebuildBoardList()
        }
        openPendingRoute()
    }

    /// 日付・タブ・複数選択
    func handleBoard(_ action: Action) {
        switch action {
        case let .dateSelected(date):
            selectDate(date)

        case let .stateSelected(selectedState):
            guard selectedState != state.selectedState else { return }
            state.selectedState = selectedState
            // タブを切り替えたら選択モードを抜ける。選択を持ち越さない
            state.isSelecting = false
            state.selectedIds = []

        case let .selectingChanged(isSelecting):
            guard isSelecting != state.isSelecting else { return }
            state.isSelecting = isSelecting
            state.selectedIds = []

        case let .selectionChanged(ids):
            guard state.isSelecting else { return }
            state.selectedIds = ids

        case .bulkActionTapped(.request):
            presentRequest(for: selection.targets(for: .request))

        case let .bulkActionTapped(quickAction):
            performBulk(quickAction)

        default:
            break
        }
    }

    /// 家事の行の操作と、詳細・完了にするシート
    func handleItem(_ action: Action) {
        switch action {
        case let .itemTapped(id):
            guard let item = boardItem(id: id) else { return }
            // 保存される前の仮の行は、詳細を開かずに、保存を待つよう伝える
            guard !houseworkListStore.isSaving(item.originalItem) else {
                state.error = .houseworkNotSavedYet
                return
            }
            state.detailPath.append(item)

        case let .detailPathChanged(path):
            state.detailPath = path

        case let .completeTapped(id):
            guard let item = boardItem(id: id) else { return }
            presentCompletion(for: item)

        case .thanksTapped, .menuActionSelected:
            handleRowAction(action)

        case .completionDismissed:
            guard completion != nil else { return }
            closeCompletion()
            openPendingRoute()

        default:
            break
        }
    }

    /// 家事の行のハート・メニュー
    func handleRowAction(_ action: Action) {
        switch action {
        case let .thanksTapped(id):
            guard let item = boardItem(id: id) else { return }
            sendThanks(to: item)

        case let .menuActionSelected(quickAction, id):
            guard let item = boardItem(id: id) else { return }
            menuActionSelected(quickAction, item: item)

        default:
            break
        }
    }

    func menuActionSelected(_ quickAction: HouseworkQuickAction, item: HouseworkBoardItem) {
        switch quickAction {
        case .complete:
            presentCompletion(for: item)

        case .sendThanks:
            presentSheet(.thanks(item))

        case .addHelper:
            presentSheet(.addHelper(item))

        case .request:
            presentRequest(for: [item])

        case .remove, .redo, .returnToIncomplete, .postponeToTomorrow, .postponeToToday:
            quickActions.send(.actionSelected(quickAction, item: item))
        }
    }

}

// MARK: - 完了にするシート

extension HouseworkBoardViewModel {

    /// ボードの上にシートや全画面の画面を出しているか
    var isPresentingModal: Bool {
        state.sheet != nil || completion != nil || request != nil || state.fullScreen != nil
    }

    func presentCompletion(for item: HouseworkBoardItem) {
        guard !isPresentingModal else { return }
        completion = HouseworkCompleteViewModel(
            item: item,
            step: .board,
            members: context.members,
            account: context.account,
            houseworkListStore: houseworkListStore,
            tasks: tasks,
            onFinish: { [weak self] outcome in
                // 閉じた後に完了が失敗したら、まとめての操作の失敗と同じくボードでエラーを出す。シートはもう閉じている
                if case let .failed(error) = outcome {
                    self?.state.error = error
                    return
                }
                self?.closeCompletion()
                self?.openPendingRoute()
            }
        )
    }

    func closeCompletion() {
        completion?.close()
        completion = nil
    }

}
