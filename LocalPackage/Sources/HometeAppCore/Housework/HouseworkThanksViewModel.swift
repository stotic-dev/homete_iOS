//
//  HouseworkThanksViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 完了した家事にありがとうを伝えるハーフモーダルの状態と操作
///
/// メッセージを添えてありがとうを伝える。すでに送っていれば、コメントの書き足し・編集になる。
/// iOSの`HouseworkThanksScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
@MainActor
@Observable
public final class HouseworkThanksViewModel: Identifiable {

    public struct State: Equatable, Sendable {

        public var draft: HouseworkThanksDraft
        /// 送っている途中か
        public var isSending: Bool
        /// 直前の送信が失敗した理由。閉じる操作（`.errorDismissed`）か次の送信で消える
        public var error: DomainError?

        public init(draft: HouseworkThanksDraft, isSending: Bool = false, error: DomainError? = nil) {
            self.draft = draft
            self.isSending = isSending
            self.error = error
        }

    }

    public enum Action: Equatable, Sendable {

        case messageChanged(String)
        case sendTapped
        /// 下へのスワイプで閉じた
        case dismissed
        /// エラーの表示を閉じた
        case errorDismissed

    }

    /// 親へ返す結果
    public enum Outcome: Equatable, Sendable {

        /// 送った。この家事に初めてありがとうを伝えたときは`isFirstThanks`が`true`になり、親が演出を出す
        case sent(isFirstThanks: Bool)
        case cancelled

    }

    enum Message {

        case action(Action)
        case sendFinished(Result<Bool, DomainError>)

    }

    public nonisolated let id: String
    public let item: HouseworkBoardItem
    public private(set) var state: State
    /// 結果を返したか、親が提示をやめたか。以降に届いた操作・非同期の結果は捨てる
    public private(set) var isClosed = false

    @ObservationIgnored private let step: HouseworkAnalyticsStep
    @ObservationIgnored private let account: Account
    @ObservationIgnored private let houseworkListStore: HouseworkListStore
    @ObservationIgnored private let tasks: TaskTracker
    /// 結果を返したら手放す。iOSの呼び出し側はViewで、`dismiss`などを捕まえるため
    @ObservationIgnored private var onFinish: (@MainActor (Outcome) -> Void)?

    /// - Parameters:
    ///   - sentThanks: すでに送ったありがとう。あればコメントの書き足し・編集として開く
    ///   - step: どの画面から開いたか。Analyticsで、ありがとうの経由を区別するために使う
    public init(
        item: HouseworkBoardItem,
        sentThanks: HouseworkThanks?,
        step: HouseworkAnalyticsStep,
        account: Account,
        houseworkListStore: HouseworkListStore,
        tasks: TaskTracker = TaskTracker(),
        onFinish: @escaping @MainActor (Outcome) -> Void
    ) {
        id = item.id
        self.item = item
        state = State(draft: .init(sentThanks: sentThanks))
        self.step = step
        self.account = account
        self.houseworkListStore = houseworkListStore
        self.tasks = tasks
        self.onFinish = onFinish
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 親が画面を閉じたときに呼ぶ。以降の操作と、送っている途中だった処理の結果を反映しない
    public func close() {
        isClosed = true
        onFinish = nil
    }

}

// MARK: - 状態の変更

private extension HouseworkThanksViewModel {

    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case let .sendFinished(.success(isFirstThanks)):
            state.isSending = false
            finish(.sent(isFirstThanks: isFirstThanks))

        case let .sendFinished(.failure(error)):
            // 入力は残し、そのまま送り直せるようにする
            state.isSending = false
            state.error = error
        }
    }

    func handle(_ action: Action) {
        switch action {
        case let .messageChanged(message):
            guard !state.isSending else { return }
            state.draft.message = message

        case .sendTapped:
            // ボタンの非活性だけに頼らず、送っている途中の再要求と、送れない入力はここで捨てる
            guard !state.isSending, state.draft.canSubmit, let cohabitantId = account.cohabitantId else { return }
            state.isSending = true
            state.error = nil
            sendThanks(comment: state.draft.trimmedMessage, cohabitantId: cohabitantId)

        case .dismissed:
            // 送っている途中は下へのスワイプで閉じられない
            guard !state.isSending else { return }
            finish(.cancelled)

        case .errorDismissed:
            state.error = nil
        }
    }

    func sendThanks(comment: String, cohabitantId: String) {
        tasks.run { [item, step, account, houseworkListStore] in
            let result: Result<Bool, DomainError>
            do {
                let isFirstThanks = try await houseworkListStore.sendThanks(
                    target: item.originalItem,
                    sender: account,
                    comment: comment,
                    cohabitantId: cohabitantId,
                    step: step
                )
                result = .success(isFirstThanks)
            } catch {
                result = .failure(DomainError.make(error) ?? .other)
            }
            self.update(.sendFinished(result))
        }
    }

    /// 結果を返す。続けて届いた非同期の結果で2度返さないよう、先に閉じる
    func finish(_ outcome: Outcome) {
        let onFinish = onFinish
        close()
        onFinish?(outcome)
    }

}
