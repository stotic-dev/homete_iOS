//
//  InquiryListViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 問い合わせの一覧の状態と操作
///
/// 一覧は設定画面と同じ`InquiryListStore`を使い、ここでの取得結果を設定画面のバッジにも反映する。
/// `state.list`はその写し。問い合わせの詳細は、設定画面のナビゲーションへ積む（`openDetail`）
@MainActor
@Observable
public final class InquiryListViewModel {

    public struct State: Equatable, Sendable {

        public var list: InquiryListState
        /// 問い合わせを作るシートを出しているか
        public var isPresentedCreation: Bool

        public init(list: InquiryListState = .init(), isPresentedCreation: Bool = false) {
            self.list = list
            self.isPresentedCreation = isPresentedCreation
        }

    }

    public enum Action: Equatable, Sendable {

        /// 一覧が出た（詳細から戻ったときも含む）
        case appeared
        /// 作成ボタンを押した
        case createTapped
        /// 問い合わせを作るシートを閉じた（下へスワイプしたときも含む）
        case creationDismissed
        /// 問い合わせを押した
        case inquiryTapped(id: String)
        /// 一覧の末尾まで表示した
        case endReached
        /// 取得に失敗したときの「再読み込み」を押した
        case retryTapped

    }

    enum Message {

        case action(Action)
        case creationFinished(Inquiry?)

    }

    public var state: State {
        State(list: inquiryListStore.state, isPresentedCreation: creation != nil)
    }

    /// 出している、問い合わせを作るシート
    public private(set) var creation: InquiryCreationViewModel?

    @ObservationIgnored private let inquiryListStore: InquiryListStore
    @ObservationIgnored private let makeCreationStore: @MainActor () -> InquiryCreationStore
    @ObservationIgnored private let openDetail: @MainActor (_ inquiryId: String) -> Void
    @ObservationIgnored private let tasks: TaskTracker

    /// - Parameters:
    ///   - makeCreationStore: 問い合わせを作るシートを出すたびに、入力の空のStoreを作る
    ///   - openDetail: 問い合わせの詳細を、設定画面のナビゲーションへ積む
    public init(
        inquiryListStore: InquiryListStore,
        makeCreationStore: @escaping @MainActor () -> InquiryCreationStore,
        openDetail: @escaping @MainActor (_ inquiryId: String) -> Void,
        tasks: TaskTracker
    ) {
        self.inquiryListStore = inquiryListStore
        self.makeCreationStore = makeCreationStore
        self.openDetail = openDetail
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 一覧を下へ引っ張ったときに取り直す。取り直し終えるまで待つ
    ///
    /// SwiftUIの`refreshable`は渡した処理が終わるまで引っ張った表示を出すため、`send(_:)`の代わりに使う
    public func pullToRefresh() async {
        await inquiryListStore.refresh()
    }

}

private extension InquiryListViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .creationFinished(inquiry):
            creation = nil
            // 作った問い合わせを一覧に足し、続けてやりとりできるよう詳細を開く
            guard let inquiry else { return }
            inquiryListStore.apply(inquiry)
            openDetail(inquiry.id)
        }
    }

    func handle(_ action: Action) {
        switch action {
        case .appeared, .retryTapped:
            // 詳細から戻ったときにも、対応状況の変化を取り直す
            refresh()

        case .createTapped:
            guard creation == nil else { return }
            creation = InquiryCreationViewModel(store: makeCreationStore(), tasks: tasks) { inquiry in
                self.update(.creationFinished(inquiry))
            }

        case .creationDismissed:
            creation = nil

        case let .inquiryTapped(id):
            openDetail(id)

        case .endReached:
            let inquiryListStore = inquiryListStore
            tasks.run {
                await inquiryListStore.loadMore()
            }
        }
    }

    func refresh() {
        tasks.run {
            await self.pullToRefresh()
        }
    }

}
