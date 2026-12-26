//
//  InquiryDetailViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 問い合わせの詳細（運営とのやりとり）の状態と操作
///
/// メッセージの取得・送信・既読は`InquiryDetailStore`が持ち、`state`はその写し
@MainActor
@Observable
public final class InquiryDetailViewModel {

    public struct State: Equatable, Sendable {

        public var detail: InquiryDetailState
        public var submission: InquirySubmission

        public init(detail: InquiryDetailState = .init(), submission: InquirySubmission = .init()) {
            self.detail = detail
            self.submission = submission
        }

    }

    public enum Action: Equatable, Sendable {

        /// 画面が出た
        case appeared
        /// アプリが前面に戻った（開いている間に届いた返信を出して既読にする）
        case becameActive
        /// 「さらに読み込む」を押した
        case loadOlderTapped
        /// 取得に失敗したときの「再読み込み」を押した
        case retryTapped
        /// 入力欄の本文を書き換えた
        case messageChanged(String)
        /// 送信ボタンを押した
        case submitTapped
        /// 送れなかったときのアラートを閉じた
        case failureDismissed

    }

    public var state: State {
        State(detail: store.state, submission: store.submission)
    }

    @ObservationIgnored private let store: InquiryDetailStore
    @ObservationIgnored private let tasks: TaskTracker

    public init(store: InquiryDetailStore, tasks: TaskTracker) {
        self.store = store
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        switch action {
        case .appeared, .becameActive, .retryTapped:
            run { await $0.load() }

        case .loadOlderTapped:
            run { await $0.loadOlder() }

        case let .messageChanged(body):
            store.submission.body = body

        case .submitTapped:
            run { await $0.submit() }

        case .failureDismissed:
            store.submission.failure = nil
        }
    }

    /// 下へ引っ張ったときに取り直す。取り直し終えるまで待つ
    ///
    /// SwiftUIの`refreshable`は渡した処理が終わるまで引っ張った表示を出すため、`send(_:)`の代わりに使う
    public func pullToRefresh() async {
        await store.load()
    }

}

private extension InquiryDetailViewModel {

    func run(_ operation: @escaping @MainActor (InquiryDetailStore) async -> Void) {
        let store = store
        tasks.run {
            await operation(store)
        }
    }

}
