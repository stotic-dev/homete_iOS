//
//  RegisterHouseworkViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 家事の登録シートの状態と操作
///
/// 「いつもの家事」から選ぶのと「新しく入力」するのを同じ登録予定リストにためて、まとめて登録する。
/// iOSの`RegisterHouseworkScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
/// メモの編集シートは子のViewModel（`memoEdit`）として持つ。初めて開いたときのチュートリアルは、画面（`RegisterHouseworkScreen`）が持つ。
@MainActor
@Observable
public final class RegisterHouseworkViewModel {

    public private(set) var state: State
    public private(set) var context: Context
    /// 出している、メモの編集シート。出し入れは`RegisterHouseworkViewModel+Memo.swift`
    public internal(set) var memoEdit: HouseworkMemoEditViewModel?
    /// 結果を返したか、呼び出し側が提示をやめたか。以降に届いた操作・非同期の結果は捨てる
    public private(set) var isClosed = false

    /// 副作用（`RegisterHouseworkViewModel+Effects.swift`）からも使う
    @ObservationIgnored let dependencies: Dependencies
    @ObservationIgnored let houseworkMetaData: DailyHouseworkMetaData
    @ObservationIgnored let step: HouseworkAnalyticsStep
    @ObservationIgnored let makeId: @MainActor () -> String
    @ObservationIgnored let now: @MainActor () -> Date
    @ObservationIgnored let makeMemoItemId: @MainActor () -> String
    @ObservationIgnored let tasks: TaskTracker
    /// 結果を返したら手放す。iOSの呼び出し側はViewで、`dismiss`などを捕まえるため
    @ObservationIgnored private var onFinish: (@MainActor (Outcome) -> Void)?
    /// 入力履歴を読み始めたか。シートを開いたときに1回だけ読む
    @ObservationIgnored private var hasStartedLoadingHistory = false

    /// - Parameters:
    ///   - dailyHouseworkList: 登録する日の家事の一覧。この日の家事として登録し、繰り返しの初期値もこの日に合わせる
    ///   - step: Analyticsに送る、登録シートを開いた画面
    ///   - makeId: 登録予定・家事・テンプレート・テンプレートの家事・画像のID。iOSではUUID、CLI・テストでは決まった値にする
    ///   - now: テンプレートの家事の更新日時
    ///   - makeMemoItemId: メモの編集シートで追加するチェックリストの項目のID
    ///   - onFinish: 登録した・登録せずに閉じたときに呼ぶ。呼び出し側はシートを閉じる。呼んだ後は手放す
    public init(
        dailyHouseworkList: DailyHouseworkList,
        step: HouseworkAnalyticsStep,
        context: Context,
        dependencies: Dependencies,
        calendar: Calendar,
        makeId: @escaping @MainActor () -> String,
        now: @escaping @MainActor () -> Date,
        makeMemoItemId: @escaping @MainActor () -> String,
        tasks: TaskTracker = TaskTracker(),
        onFinish: @escaping @MainActor (Outcome) -> Void
    ) {
        var draft = RegisterHouseworkDraft()
        // 繰り返しの各種類の初期値は、登録しようとしている日の曜日・日付にしておく
        draft.input.recurrenceInput = .init(
            kind: draft.input.recurrenceInput.kind,
            basedOn: dailyHouseworkList.metaData.indexedDate.value,
            calendar: calendar
        )
        state = State(
            draft: draft,
            selectedTab: context.frequentHouseworkContext.isEmpty ? .manual : .frequent
        )
        self.context = context
        self.dependencies = dependencies
        houseworkMetaData = dailyHouseworkList.metaData
        self.step = step
        self.makeId = makeId
        self.now = now
        self.makeMemoItemId = makeMemoItemId
        self.tasks = tasks
        self.onFinish = onFinish
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 呼び出し側がシートを閉じたときに呼ぶ。以降の操作と、途中だった処理の結果を反映しない
    public func close() {
        isClosed = true
        onFinish = nil
        memoEdit?.close()
        memoEdit = nil
    }

}

// MARK: - 状態の変更

extension RegisterHouseworkViewModel {

    /// 状態の変更はここに集める。副作用の結果もここへ戻す
    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case let .historyLoaded(history):
            state.history = history

        case let .imagesLoaded(result):
            state.isProcessing = false
            imagesLoaded(result)

        case let .registerFinished(result):
            state.isProcessing = false
            registerFinished(result)
        }
    }

}

private extension RegisterHouseworkViewModel {

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case .appeared:
            // シートを開いたときに1回だけ読む
            guard !hasStartedLoadingHistory else { return }
            hasStartedLoadingHistory = true
            startLoadingHistory()

        case let .contextChanged(context):
            self.context = context
            turnOffUnavailableSaveAsFrequent()

        case let .tabSelected(tab):
            state.selectedTab = tab

        case .inputChanged, .titleChanged, .pointChanged, .categoryChanged, .savesAsFrequentChanged,
             .recurrenceChanged, .historyTapped:
            editInput(action)

        case .queueTapped, .pendingEntriesTapped, .pendingEntryRemoved, .requesteeSelected, .registerTapped:
            handlePendingEntries(action)

        case .frequentItemToggled, .frequentLimitTapped, .frequentLimitPaywallTapped, .manageFrequentTapped,
             .frequentSaveFailureConfirmed:
            handleFrequent(action)

        case .memoTapped, .memoDismissed:
            handleMemo(action)

        case .addImageTapped, .imagesPicked, .imagePremiumTapped, .imageTapped, .imageRemoveConfirmed:
            handleImage(action)

        case .cancelTapped, .discardConfirmed, .presentationDismissed, .requestFailureConfirmed, .imageErrorDismissed,
             .errorDismissed:
            handleDismissal(action)
        }
    }

    /// 閉じる操作（登録シート自体・上に出したもの・エラー）
    func handleDismissal(_ action: Action) {
        switch action {
        case .cancelTapped:
            guard state.draft.hasInput else {
                finish(.cancelled)
                return
            }
            state.presentation = .discardConfirmation

        case .discardConfirmed:
            finish(.cancelled)

        case let .presentationDismissed(presentation):
            guard state.presentation == presentation else { return }
            state.presentation = nil

        case let .requestFailureConfirmed(alsoFrequentSaveFailed):
            // 家事は登録できているので、登録した結果として閉じる。いつもの家事の保存にも失敗していれば、続けて知らせる
            if alsoFrequentSaveFailed {
                state.presentation = .frequentSaveFailureAlert
            } else {
                finish(.registered)
            }

        case .imageErrorDismissed:
            state.imageError = nil

        case .errorDismissed:
            state.error = nil

        default:
            break
        }
    }

    /// 「新しく入力」タブの入力
    func editInput(_ action: Action) {
        switch action {
        case let .inputChanged(input):
            state.draft.input = input

        case let .titleChanged(title):
            state.draft.input.title = title

        case let .pointChanged(point):
            state.draft.input.point = point

        case let .categoryChanged(categoryId):
            state.draft.input.categoryId = categoryId

        case let .savesAsFrequentChanged(savesAsFrequent):
            guard !savesAsFrequent || saveAsFrequentState.isAvailable else { return }
            state.draft.input.savesAsFrequent = savesAsFrequent

        case let .recurrenceChanged(recurrence):
            guard context.canSetRecurrence else { return }
            state.draft.input.recurrenceInput = recurrence

        case let .historyTapped(item):
            // 名前だけでなく完了ポイントも戻す。ポイントを毎回入れ直さずに済ませるのが履歴の目的のため
            state.draft.input.title = item.title
            state.draft.input.point = item.point
            state.history.moveToFrontIfExists(item.title)
            startSavingHistory(state.history)

        default:
            break
        }
        turnOffUnavailableSaveAsFrequent()
    }

    /// 名前を変えて重複・上限に当たったら、「いつもの家事に保存する」をオンのままにしない
    func turnOffUnavailableSaveAsFrequent() {
        guard state.draft.input.savesAsFrequent, !saveAsFrequentState.isAvailable else { return }
        state.draft.input.savesAsFrequent = false
    }

    /// 登録予定リストの操作と、お願いする人の選択と、登録
    func handlePendingEntries(_ action: Action) {
        switch action {
        case .queueTapped:
            guard state.draft.canQueueCurrentInput else { return }
            state.draft.queueCurrentInput(id: makeId())

        case .pendingEntriesTapped:
            guard !pendingEntries.isEmpty else { return }
            state.presentation = .pendingEntries

        case let .pendingEntryRemoved(entry):
            state.draft.remove(entry)

        case let .requesteeSelected(requesteeId):
            // 登録の途中は変えない。選べない人（自分・メンバーでない人）は受け付けない
            guard !state.isProcessing,
                  requesteeId.map({ id in requestCandidates.contains { $0.id == id } }) ?? true else { return }
            state.requesteeId = requesteeId

        case .registerTapped:
            // ボタンの非活性だけに頼らず、登録の途中の再要求と、登録できない入力はここで捨てる
            guard canRegister, !state.isProcessing, let cohabitantId = context.account.cohabitantId else { return }
            state.isProcessing = true
            let entries = pendingEntries
            startRegister(entries, cohabitantId: cohabitantId, historyToSave: recordHistory(entries))

        default:
            break
        }
    }

    /// 「新しく入力」で登録する家事を入力履歴に加える
    /// - Returns: 保存する入力履歴。「新しく入力」で登録する家事が無ければ`nil`
    func recordHistory(_ entries: [PendingEntry]) -> HouseworkHistoryList? {
        let manualEntries = entries.filter { $0.registerSource == .manual }
        guard !manualEntries.isEmpty else { return nil }
        for entry in manualEntries {
            state.history.addNewHistory(.init(title: entry.title, point: entry.point))
        }
        return state.history
    }

    /// いつもの家事の選択・上限・管理画面・保存の失敗
    func handleFrequent(_ action: Action) {
        switch action {
        case let .frequentItemToggled(itemId):
            // 無料プランで上限を超えた分のいつもの家事は選べない
            guard !unusableFrequentItemIds.contains(itemId) else { return }
            state.draft.toggleFrequentItem(itemId)

        case .frequentLimitTapped:
            dependencies.frequentHouseworkStore?.logLimitReached(step: .register)
            state.presentation = .frequentLimitAlert

        case .frequentLimitPaywallTapped:
            state.presentation = .frequentLimitPaywall

        case .manageFrequentTapped:
            state.presentation = .frequentManagement

        case .frequentSaveFailureConfirmed:
            // 家事は登録できているので、登録した結果として閉じる
            finish(.registered)

        default:
            break
        }
    }

    /// 入力中の家事に添える画像
    func handleImage(_ action: Action) {
        switch action {
        case let .addImageTapped(source):
            guard case .available = imageAddState, !state.isProcessing else { return }
            state.presentation = .imagePicker(source)

        case let .imagesPicked(originals):
            state.presentation = nil
            guard !originals.isEmpty, !state.isProcessing else { return }
            state.isProcessing = true
            startLoadingImages(originals)

        case .imagePremiumTapped:
            guard imageAddState == .premiumRequired else { return }
            state.presentation = .imagePaywall

        case let .imageTapped(imageId):
            guard state.draft.input.images.contains(where: { $0.id == imageId }) else { return }
            state.presentation = .imageRemoveConfirmation(imageId)

        case let .imageRemoveConfirmed(imageId):
            state.draft.removeImage(imageId)
            state.presentation = nil

        default:
            break
        }
    }

    func imagesLoaded(_ result: Result<[HouseworkImageUpload], any Error>) {
        switch result {
        case let .success(uploads):
            // 読み込んでいる間に枚数が変わっていても、上限を超えて添えない
            state.draft.input.images += uploads.prefix(remainingImageCount)

        case let .failure(error):
            handleError(error)
        }
    }

    func registerFinished(_ result: RegisterResult) {
        switch result {
        case .registered:
            finish(.registered)

        case .frequentSaveFailed:
            state.presentation = .frequentSaveFailureAlert

        case let .requestFailed(alsoFrequentSaveFailed):
            state.presentation = .requestFailureAlert(alsoFrequentSaveFailed: alsoFrequentSaveFailed)

        case let .failed(error):
            handleError(error)
        }
    }

    func handleError(_ error: any Error) {
        if let error = error as? HouseworkImageError {
            state.imageError = error
        } else {
            state.error = DomainError.make(error) ?? .other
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

/// 状態を書き換えるため、子のシートの出し入れ（`RegisterHouseworkViewModel+Memo.swift`）と分けてここに置く
extension RegisterHouseworkViewModel {

    func memoEditFinished(_ outcome: HouseworkMemoEditViewModel.Outcome) {
        // シートのViewModelは結果を返したときに自分で閉じている
        memoEdit = nil
        // まだ保存していない家事なので、すべて消したメモは「メモなし」に戻す
        if case let .saved(memo) = outcome {
            state.draft.input.memo = memo.isEmpty ? nil : memo
        }
    }

}
