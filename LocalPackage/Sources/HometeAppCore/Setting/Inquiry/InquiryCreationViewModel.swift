//
//  InquiryCreationViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 問い合わせを作るシートの状態と操作
///
/// 入力と送信は`InquiryCreationStore`が持ち、`state`はその写しと、破棄の確認を出しているかをまとめたもの。
/// 作り終えた・入力を破棄したら、シートを出している親へ伝える（`onFinish`）
@MainActor
@Observable
public final class InquiryCreationViewModel: Identifiable {

    public struct State: Equatable, Sendable {

        public var category: InquiryCategory?
        public var submission: InquirySubmission
        /// 入力を破棄するかの確認を出しているか
        public var isPresentedDiscardConfirm: Bool

        public init(
            category: InquiryCategory? = nil,
            submission: InquirySubmission = .init(),
            isPresentedDiscardConfirm: Bool = false
        ) {
            self.category = category
            self.submission = submission
            self.isPresentedDiscardConfirm = isPresentedDiscardConfirm
        }

    }

    public enum Action: Equatable, Sendable {

        /// 種類を選んだ
        case categorySelected(InquiryCategory?)
        /// 本文を書き換えた
        case bodyChanged(String)
        /// 閉じるボタンを押した
        case closeTapped
        /// 破棄の確認で「破棄する」を押した
        case discardConfirmed
        /// 破棄の確認を閉じた
        case discardConfirmDismissed
        /// 送信ボタンを押した
        case submitTapped
        /// 送れなかったときのアラートを閉じた
        case failureDismissed

    }

    enum Message {

        case action(Action)
        case submitted(Inquiry?)

    }

    public nonisolated let id = UUID()

    public var state: State {
        State(
            category: store.category,
            submission: store.submission,
            isPresentedDiscardConfirm: isPresentedDiscardConfirm
        )
    }

    /// 送信ボタンを押せるか
    public var canSubmit: Bool {
        store.canSubmit
    }

    /// 下へスワイプして閉じられないようにするか。書いた内容を失わないようにする
    public var isDismissDisabled: Bool {
        store.hasInput || store.submission.isSending
    }

    private var isPresentedDiscardConfirm = false
    @ObservationIgnored private let store: InquiryCreationStore
    @ObservationIgnored private let tasks: TaskTracker
    /// 作り終えた（作った問い合わせ）・入力を破棄した（`nil`）ことを親へ伝える。伝えたら手放す
    @ObservationIgnored private var onFinish: (@MainActor (Inquiry?) -> Void)?

    public init(
        store: InquiryCreationStore,
        tasks: TaskTracker,
        onFinish: @escaping @MainActor (Inquiry?) -> Void
    ) {
        self.store = store
        self.tasks = tasks
        self.onFinish = onFinish
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

private extension InquiryCreationViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .submitted(inquiry):
            // 送れなかったときは入力を残し、アラートを出す（`submission.failure`）
            guard let inquiry else { return }
            finish(inquiry)
        }
    }

    func handle(_ action: Action) {
        switch action {
        case let .categorySelected(category):
            store.category = category

        case let .bodyChanged(body):
            store.submission.body = body

        case .closeTapped:
            if store.hasInput {
                isPresentedDiscardConfirm = true
            } else {
                finish(nil)
            }

        case .discardConfirmed:
            isPresentedDiscardConfirm = false
            finish(nil)

        case .discardConfirmDismissed:
            isPresentedDiscardConfirm = false

        case .submitTapped:
            submit()

        case .failureDismissed:
            store.submission.failure = nil
        }
    }

    func submit() {
        guard store.canSubmit else { return }
        let store = store
        tasks.run {
            let inquiry = await store.submit()
            self.update(.submitted(inquiry))
        }
    }

    func finish(_ inquiry: Inquiry?) {
        let onFinish = onFinish
        self.onFinish = nil
        onFinish?(inquiry)
    }

}
