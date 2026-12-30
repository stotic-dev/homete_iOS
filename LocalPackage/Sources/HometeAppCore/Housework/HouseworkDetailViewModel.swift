//
//  HouseworkDetailViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 家事詳細の画面の状態と操作
///
/// iOSの`HouseworkDetailScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
/// 完了にする・ありがとうを伝える・メモの編集・手伝った人を足す・お願いする人を選ぶシートは、
/// 子のViewModel（`completion`・`thanks`・`memoEdit`・`addHelper`・`request`）として持つ。
/// まわす日のカレンダーは、まだ中身のViewModelが無いため、出すかどうか（`State.presentedSheet`）だけを持つ。
/// 画像の欄は、子のViewModel（`image`）として持つ。表示している家事とプランは、変わるたびに子へ渡す。
@MainActor
@Observable
public final class HouseworkDetailViewModel {

    public private(set) var state: State {
        didSet {
            guard state.item != oldValue.item else { return }
            image.update(.itemChanged(state.item))
        }
    }

    public private(set) var context: Context {
        didSet {
            guard context != oldValue else { return }
            image.update(.contextChanged(.init(context)))
        }
    }

    /// 画像の欄
    public let image: HouseworkDetailImageViewModel
    /// 出している、完了にするシート。出し入れは`HouseworkDetailViewModel+ChildSheets.swift`
    public internal(set) var completion: HouseworkCompleteViewModel?
    /// 出している、ありがとうを伝えるシート。出し入れは`HouseworkDetailViewModel+ChildSheets.swift`
    public internal(set) var thanks: HouseworkThanksViewModel?
    /// 出している、メモの編集シート。出し入れは`HouseworkDetailViewModel+ChildSheets.swift`
    public internal(set) var memoEdit: HouseworkMemoEditViewModel?
    /// 出している、手伝った人を足すシート。出し入れは`HouseworkDetailViewModel+ChildSheets.swift`
    public internal(set) var addHelper: HouseworkAddHelperViewModel?
    /// 出している、お願いする人を選ぶシート。出し入れは`HouseworkDetailViewModel+ChildSheets.swift`
    public internal(set) var request: HouseworkRequestViewModel?
    /// 結果を返したか、呼び出し側が提示をやめたか。以降に届いた操作・非同期の結果は捨てる
    public private(set) var isClosed = false
    /// 家事の一覧の変化で、表示している家事を最新の記録に合わせた回数
    ///
    /// iOSで、一覧の変化で変わったときだけアニメーションを付けるのに使う。チェックの切り替えのように操作ですぐ変えたときは付けない
    public private(set) var storeSyncCount = 0

    /// 副作用（`HouseworkDetailViewModel+Effects.swift`）からも使う
    @ObservationIgnored let houseworkListStore: HouseworkListStore
    @ObservationIgnored let makeMemoItemId: @MainActor () -> String
    @ObservationIgnored let tasks: TaskTracker
    /// 開いた家事が、まだ登録されていない家事（テンプレートから出している家事）だったときの、その家事
    ///
    /// 完了・「やらない」を楽観的に一覧へ出すと、登録済みとして取り込む。操作が失敗して一覧から消えたら、これに戻す
    @ObservationIgnored private let unregisteredItem: HouseworkBoardItem?
    /// 結果を返したら手放す。iOSの呼び出し側はViewで、`dismiss`などを捕まえるため
    @ObservationIgnored private var onFinish: (@MainActor (Outcome) -> Void)?

    /// - Parameters:
    ///   - item: 開いた家事
    ///   - makeMemoItemId: メモの編集シートで追加するチェックリストの項目のID。iOSではUUID、CLI・テストでは決まった値にする
    ///   - makeImageId: 画像の欄で上げる画像のID。iOSではUUID、CLI・テストでは決まった値にする
    ///   - onFinish: 「やらない」にした・別の日へまわしたときに呼ぶ。呼び出し側は詳細を閉じる。呼んだ後は手放す
    public init(
        item: HouseworkBoardItem,
        context: Context,
        houseworkListStore: HouseworkListStore,
        makeMemoItemId: @escaping @MainActor () -> String,
        makeImageId: @escaping @MainActor () -> String,
        tasks: TaskTracker = TaskTracker(),
        onFinish: @escaping @MainActor (Outcome) -> Void
    ) {
        state = State(item: item)
        unregisteredItem = item.isRegistered ? nil : item
        self.context = context
        image = HouseworkDetailImageViewModel(
            item: item,
            context: .init(context),
            houseworkListStore: houseworkListStore,
            makeImageId: makeImageId,
            tasks: tasks
        )
        self.houseworkListStore = houseworkListStore
        self.makeMemoItemId = makeMemoItemId
        self.tasks = tasks
        self.onFinish = onFinish
        observeStoredItems()
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 呼び出し側が画面を閉じたときに呼ぶ。以降の操作と、途中だった処理の結果を反映しない
    public func close() {
        isClosed = true
        onFinish = nil
        completion?.close()
        completion = nil
        thanks?.close()
        thanks = nil
        memoEdit?.close()
        memoEdit = nil
        addHelper?.close()
        addHelper = nil
        request?.close()
        request = nil
        image.close()
    }

}

// MARK: - 状態の変更

extension HouseworkDetailViewModel {

    /// 状態の変更はここに集める。副作用の結果もここへ戻す
    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case .storedItemsChanged:
            syncItemWithStore()

        case let .commandFinished(action, result):
            state.isProcessing = false
            commandFinished(action, result)

        case let .memoSaveFinished(result):
            state.isProcessing = false
            if case let .failure(error) = result {
                handleMemoError(error)
            }

        case let .memoCheckSaveFinished(target, result):
            state.isSavingMemoCheck = false
            if case let .failure(error) = result {
                // 保存を待たずに反映したチェックを、最新の記録（無ければ切り替える前の家事）に戻す
                state.item = houseworkListStore.items.item(target.originalItem)
                    .map { .init(originalItem: $0, isRegistered: true) } ?? target
                handleMemoError(error)
            }

        case let .postponeFinished(result):
            state.isProcessing = false
            postponeFinished(result)

        case let .completionFailed(error):
            state.error = error
        }
    }

}

private extension HouseworkDetailViewModel {

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case let .contextChanged(context):
            self.context = context

        case let .actionTapped(detailAction):
            tapped(detailAction)

        case .sheetDismissed, .sheetDisappeared:
            handleSheet(action)

        case .postponeDateSelected, .postponeConfirmed, .postponeConfirmationDismissed:
            handlePostpone(action)

        case .thanksDismissed, .thanksDisappeared:
            handleThanksSheet(action)

        case .completionDismissed, .addHelperDismissed, .requestDismissed, .editMemoTapped, .memoEditDismissed:
            handleChild(action)

        case let .memoChecklistItemToggled(checklistItemId):
            toggleMemoCheck(checklistItemId)

        case .memoNotEditableAlertDismissed:
            state.isPresentedMemoNotEditableAlert = false

        case .errorDismissed:
            state.error = nil
        }
    }

    func tapped(_ action: HouseworkDetailAction) {
        // ボタンの非活性だけに頼らず、処理の途中の操作と、今の家事に出していないアクションはここで捨てる
        guard !state.isProcessing, actions.contains(action) else { return }
        switch action {
        case .complete:
            presentCompletion()

        case .sendThanks, .addThanksMessage, .editThanksMessage:
            presentThanks()

        case .addHelper:
            presentAddHelper()

        case .request, .reassignRequest:
            presentRequest()

        case .postpone:
            state.presentedSheet = .postponeDatePicker

        case .redo, .returnToIncomplete, .withdrawRequest, .remove:
            guard let cohabitantId = context.account.cohabitantId else { return }
            state.isProcessing = true
            startCommand(action, target: state.item, cohabitantId: cohabitantId)
        }
    }

    /// カレンダーのシートの操作
    func handleSheet(_ action: Action) {
        switch action {
        case .sheetDismissed:
            state.presentedSheet = nil

        case .sheetDisappeared(.postponeDatePicker):
            // 確認のアラートを出すことがあるため、カレンダーが閉じきってからまわす。閉じている途中に出すと表示されないことがある
            guard let date = state.pendingPostponeDate else { return }
            state.pendingPostponeDate = nil
            guard let cohabitantId = context.account.cohabitantId else { return }
            state.isProcessing = true
            startPostponeIfNeeded(state.item, to: date, cohabitantId: cohabitantId)

        default:
            break
        }
    }

    /// まわす日の選択と、確認のアラートの操作
    func handlePostpone(_ action: Action) {
        switch action {
        case let .postponeDateSelected(date):
            guard state.presentedSheet == .postponeDatePicker else { return }
            state.pendingPostponeDate = date
            state.presentedSheet = nil

        case let .postponeConfirmed(confirmation):
            state.postponeConfirmation = nil
            guard let cohabitantId = context.account.cohabitantId else { return }
            startPostpone(confirmation, cohabitantId: cohabitantId)

        case .postponeConfirmationDismissed:
            state.postponeConfirmation = nil

        default:
            break
        }
    }

    /// ありがとうを伝えるシート（子のViewModel）を閉じる操作
    func handleThanksSheet(_ action: Action) {
        switch action {
        case .thanksDismissed:
            // 送っている途中は全画面の通信中の表示で、シートを閉じられない
            guard let thanks, !thanks.state.isSending else { return }
            closeThanks()

        case .thanksDisappeared:
            // シートの上ではなく、閉じた後の詳細画面に演出を出す。シートを閉じるのを演出で待たせないため
            guard state.hasPendingThanksFeedback else { return }
            state.hasPendingThanksFeedback = false
            state.thanksFeedbackCount += 1

        default:
            break
        }
    }

    /// 完了にする・手伝った人を足す・メモの編集シート（子のViewModel）の出し入れ
    func handleChild(_ action: Action) {
        switch action {
        case .completionDismissed:
            guard completion != nil else { return }
            closeCompletion()

        case .addHelperDismissed:
            // 保存している途中は全画面の通信中の表示で、シートを閉じられない
            guard let addHelper, !addHelper.state.isSaving else { return }
            closeAddHelper()

        case .requestDismissed:
            // お願いしている途中は全画面の通信中の表示で、シートを閉じられない
            guard let request, !request.state.isSaving else { return }
            closeRequest()

        case .editMemoTapped:
            presentMemoEdit()

        case .memoEditDismissed:
            // 書きかけのメモがあるときは閉じられない（#558）
            guard let memoEdit, memoEdit.state.canDismiss else { return }
            closeMemoEdit()

        default:
            break
        }
    }

    func toggleMemoCheck(_ checklistItemId: HouseworkMemoChecklistItem.ID) {
        let target = state.item
        guard let cohabitantId = context.account.cohabitantId,
              let memo = target.originalItem.memo,
              !state.isSavingMemoCheck,
              let toggledItem = try? target.originalItem.updateMemo(
                  memo.toggled(checklistItemId),
                  limitPolicy: memoLimitPolicy
              ) else { return }

        // 保存を待たずにチェックを反映し、失敗したら元に戻す
        state.item = .init(originalItem: toggledItem, isRegistered: target.isRegistered)
        state.isSavingMemoCheck = true
        startMemoCheckSave(checklistItemId, target: target, cohabitantId: cohabitantId, limitPolicy: memoLimitPolicy)
    }

    func syncItemWithStore() {
        // テンプレートの家事を別の日へまわすと、元の日に同じIDの記録が残る。画面を閉じる前にその記録
        // （「やらない」）へ切り替わって見えないよう、反映しない
        guard let storedItem = houseworkListStore.items.item(state.item.originalItem) else {
            // 未登録の家事への操作が失敗し、楽観的に出した家事が一覧から消えた。未登録のまま開いた状態に戻す
            if let unregisteredItem, state.item.isRegistered {
                state.item = unregisteredItem
                storeSyncCount += 1
            }
            return
        }
        guard !storedItem.isPostponedRecord else { return }
        state.item = .init(originalItem: storedItem, isRegistered: true)
        storeSyncCount += 1
    }

    func commandFinished(_ action: HouseworkDetailAction, _ result: Result<Void, any Error>) {
        switch result {
        case .success:
            if action == .remove {
                finish(.removed)
            }

        case let .failure(error):
            state.error = DomainError.make(error)
        }
    }

    func handleMemoError(_ error: any Error) {
        if error as? HouseworkMemoError == .notEditable {
            state.isPresentedMemoNotEditableAlert = true
        } else {
            state.error = DomainError.make(error)
        }
    }

    func postponeFinished(_ result: Result<HouseworkPostponeResult, any Error>) {
        switch result {
        case .success(.postponed):
            finish(.postponed)

        case let .success(.needsConfirmation(confirmation)):
            state.postponeConfirmation = confirmation

        case .success(.skipped):
            break

        case let .failure(error):
            state.error = DomainError.make(error)
        }
    }

    /// 結果を返す。続けて届いた非同期の結果で2度返さないよう、先に閉じる
    func finish(_ outcome: Outcome) {
        let onFinish = onFinish
        close()
        onFinish?(outcome)
    }

}

// MARK: - 子のシートの結果

extension HouseworkDetailViewModel {

    func thanksFinished(_ outcome: HouseworkThanksViewModel.Outcome) {
        if outcome == .sent(isFirstThanks: true) {
            state.hasPendingThanksFeedback = true
        }
        closeThanks()
    }

    func memoEditFinished(_ outcome: HouseworkMemoEditViewModel.Outcome) {
        // シートのViewModelは結果を返したときに自分で閉じている
        memoEdit = nil
        guard case let .saved(memo) = outcome,
              let cohabitantId = context.account.cohabitantId else { return }
        state.isProcessing = true
        startMemoSave(memo, target: state.item, cohabitantId: cohabitantId, limitPolicy: memoLimitPolicy)
    }

}
