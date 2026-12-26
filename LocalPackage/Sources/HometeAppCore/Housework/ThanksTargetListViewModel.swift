//
//  ThanksTargetListViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// ありがとうを伝えられる家事の一覧（今日の家事・過去のありがとう漏れ）の状態と操作
///
/// ハートのタップでありがとうだけを、行のタップでメッセージを添えて伝える（子のViewModel`thanks`）。
/// 選択モードでは、選んだ家事へ一括でありがとうを送る。並べる家事は家事の一覧から`Summary`で求める。
/// iOSの`ThanksTargetListScreen`・`PastThanksTargetListScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
@MainActor
@Observable
public final class ThanksTargetListViewModel<Summary: ThanksTargetSummary> {

    /// 画面の外から決まる値
    public struct Context: Equatable, Sendable {

        public var now: Date
        public var members: CohabitantMemberList
        /// 操作している本人
        public var account: Account

        public init(now: Date, members: CohabitantMemberList, account: Account) {
            self.now = now
            self.members = members
            self.account = account
        }

    }

    public struct State: Equatable, Sendable {

        /// 複数選択モードかどうか
        public var isSelecting: Bool
        /// 複数選択モードで選択中の家事のID
        public var selectedIDs: Set<String>
        /// 初めてありがとうを伝えた回数。増えるたびにありがとうの演出を出す
        public var thanksFeedbackCount: Int
        /// メッセージを添えるシートで初めてありがとうを伝え、シートが閉じきるのを待って演出を出す
        public var hasPendingThanksFeedback: Bool
        /// 直前のありがとうが失敗した理由。閉じる操作（`.errorDismissed`）で消える
        public var error: DomainError?

        public init(
            isSelecting: Bool = false,
            selectedIDs: Set<String> = [],
            thanksFeedbackCount: Int = 0,
            hasPendingThanksFeedback: Bool = false,
            error: DomainError? = nil
        ) {
            self.isSelecting = isSelecting
            self.selectedIDs = selectedIDs
            self.thanksFeedbackCount = thanksFeedbackCount
            self.hasPendingThanksFeedback = hasPendingThanksFeedback
            self.error = error
        }

    }

    public enum Action: Equatable, Sendable {

        /// 日時・メンバー・アカウントが変わった
        case contextChanged(Context)
        /// 行を押した（メッセージを添えるシートを出す）
        case rowTapped(itemId: String)
        /// ハートを押した（ありがとうだけを伝える）
        case heartTapped(itemId: String)
        /// 「選択」・選択をやめるボタンを押した
        case selectingChanged(Bool)
        /// 選択モードで、選んでいる家事を変えた
        case selectionChanged(Set<String>)
        /// 選んだ家事へ一括でありがとうを送るボタンを押した
        case bulkThanksTapped
        /// メッセージを添えるシートを下へスワイプして閉じた
        case thanksDismissed
        /// メッセージを添えるシートが閉じきった
        case thanksDisappeared
        /// エラーの表示を閉じた
        case errorDismissed

    }

    enum Message {

        case action(Action)
        /// ハート・一括のありがとうが終わった。`Bool`は初めてありがとうを伝えた家事があったか
        case sendFinished(Result<Bool, DomainError>)
        case thanksFinished(HouseworkThanksViewModel.Outcome)

    }

    public private(set) var state = State()
    public private(set) var context: Context
    /// 出している、メッセージを添えるシート
    public private(set) var thanks: HouseworkThanksViewModel?
    /// 親が提示をやめたか。以降に届いた操作・非同期の結果は捨てる
    public private(set) var isClosed = false

    /// 一覧を開いた日時。過去の一覧では、これ以降に送った家事も送信済みとして残す
    @ObservationIgnored private let openedAt: Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let houseworkListStore: HouseworkListStore
    @ObservationIgnored private let tasks: TaskTracker

    public init(
        context: Context,
        houseworkListStore: HouseworkListStore,
        calendar: Calendar,
        tasks: TaskTracker = TaskTracker()
    ) {
        self.context = context
        openedAt = context.now
        self.calendar = calendar
        self.houseworkListStore = houseworkListStore
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 親が画面を閉じたときに呼ぶ。以降の操作と、途中だった処理の結果を反映しない
    public func close() {
        isClosed = true
        closeThanks()
    }

}

// MARK: - 状態から求める値

public extension ThanksTargetListViewModel {

    /// 並べる家事。家事の一覧・日時が変わるたびに求め直す
    var summary: Summary {
        Summary.make(storedAllItems: houseworkListStore.items, query: .init(
            members: context.members,
            ownUserId: context.account.id,
            now: context.now,
            calendar: calendar,
            openedAt: openedAt
        ))
    }

    /// 複数選択の状態
    var selection: ThanksTargetSelection {
        .init(items: summary.thankableItems, selectedIDs: state.selectedIDs, ownUserId: context.account.id)
    }

}

// MARK: - 状態の変更

private extension ThanksTargetListViewModel {

    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case let .sendFinished(.success(isFirstThanks)):
            // 何件伝えても演出は1回だけにする
            if isFirstThanks {
                state.thanksFeedbackCount += 1
            }

        case let .sendFinished(.failure(error)):
            state.error = error

        case let .thanksFinished(outcome):
            // シートの上ではなく、閉じきった後の一覧に演出を出す
            if outcome == .sent(isFirstThanks: true) {
                state.hasPendingThanksFeedback = true
            }
            closeThanks()
        }
    }

    func handle(_ action: Action) {
        switch action {
        case let .contextChanged(context):
            self.context = context

        case let .rowTapped(itemId):
            // 選択モード中は、行のタップは選択の切り替えになる
            guard !state.isSelecting, let item = item(itemId) else { return }
            presentThanks(item)

        case let .heartTapped(itemId):
            // 選択モード中と、送った家事にはハートを出していない
            guard !state.isSelecting, let item = item(itemId), selection.isSelectable(item) else { return }
            sendThanks(to: [item], isBulk: false)

        case .selectingChanged, .selectionChanged, .bulkThanksTapped:
            handleSelection(action)

        case .thanksDismissed, .thanksDisappeared:
            handleThanksSheet(action)

        case .errorDismissed:
            state.error = nil
        }
    }

    /// メッセージを添えるシートの閉じ方
    func handleThanksSheet(_ action: Action) {
        switch action {
        case .thanksDismissed:
            // 送っている途中は下へのスワイプで閉じられない
            guard let thanks, !thanks.state.isSending else { return }
            closeThanks()

        case .thanksDisappeared:
            guard state.hasPendingThanksFeedback else { return }
            state.hasPendingThanksFeedback = false
            state.thanksFeedbackCount += 1

        default:
            break
        }
    }

    /// 複数選択の操作
    func handleSelection(_ action: Action) {
        switch action {
        case let .selectingChanged(isSelecting):
            // 選べる家事が無いときは「選択」を出していない
            guard !isSelecting || selection.hasSelectableItems else { return }
            state.isSelecting = isSelecting

        case let .selectionChanged(selectedIDs):
            guard state.isSelecting else { return }
            state.selectedIDs = selectedIDs

        case .bulkThanksTapped:
            let targets = selection.targets
            guard state.isSelecting, !targets.isEmpty else { return }
            // 家事ボードの一括操作と同じく、対象を確定したらすぐに選択モードを抜け、書き込みの完了は待たない。
            // まとめて書き込むので失敗したときは全件が反映されておらず、エラーを見たユーザーは選び直せばよい
            state.isSelecting = false
            sendThanks(to: targets, isBulk: true)

        default:
            break
        }
    }

    func item(_ itemId: String) -> HouseworkBoardItem? {
        summary.thankableItems.first { $0.id == itemId }
    }

    /// ありがとうだけを伝える（コメントがないので通知は送らない）
    func sendThanks(to items: [HouseworkBoardItem], isBulk: Bool) {
        guard let cohabitantId = context.account.cohabitantId else { return }
        tasks.run { [account = context.account, houseworkListStore] in
            let result: Result<Bool, DomainError>
            do {
                let isFirstThanks = if isBulk {
                    try await houseworkListStore.performBulk(
                        .sendThanks,
                        on: items,
                        account: account,
                        cohabitantId: cohabitantId,
                        step: .commentPrompt
                    )
                } else {
                    try await houseworkListStore.perform(
                        .sendThanks,
                        on: items[0],
                        account: account,
                        cohabitantId: cohabitantId,
                        step: .commentPrompt
                    )
                }
                result = .success(isFirstThanks)
            } catch {
                result = .failure(DomainError.make(error) ?? .other)
            }
            self.update(.sendFinished(result))
        }
    }

    func presentThanks(_ item: HouseworkBoardItem) {
        guard thanks == nil else { return }
        thanks = HouseworkThanksViewModel(
            item: item,
            sentThanks: item.sentThanks(ownUserId: context.account.id),
            step: .commentPrompt,
            account: context.account,
            houseworkListStore: houseworkListStore,
            tasks: tasks,
            onFinish: { [weak self] outcome in
                self?.update(.thanksFinished(outcome))
            }
        )
    }

    func closeThanks() {
        thanks?.close()
        thanks = nil
    }

}
