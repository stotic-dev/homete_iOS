//
//  PastIncompleteHouseworkViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// ダッシュボードの「やり残している家事」（昨日以前の未完了の家事）の状態と操作
///
/// iOSの`PastIncompleteHouseworkComponent`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// 家事の一覧の正は`HouseworkListStore`で、`list`はその写しを昨日以前の未完了に絞ったもの。
/// 完了にするハーフモーダルを出すか（`completion`）はこのViewModelを唯一の正にする。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集める。
@MainActor
@Observable
public final class PastIncompleteHouseworkViewModel {

    /// 一覧の組み立て・完了にするシートに使う、画面の外から決まる値
    public struct Context: Equatable, Sendable {

        public var now: Date
        public var members: CohabitantMemberList
        /// 操作している本人
        public var account: Account
        /// プランで閲覧できる期間。プレミアムだけ、一覧の末尾でさらに前の家事を読み込む
        public var storagePolicy: HouseworkStoragePolicy

        public init(
            now: Date,
            members: CohabitantMemberList,
            account: Account,
            storagePolicy: HouseworkStoragePolicy
        ) {
            self.now = now
            self.members = members
            self.account = account
            self.storagePolicy = storagePolicy
        }

    }

    /// さらに前の家事の読み込みの状態
    public enum OlderPeriodState: Equatable, Sendable {

        case idle
        case loading
        /// 読み込んだ期間に家事が1件も無かった。それより前は読み込まない
        case reachedEnd

    }

    public struct State: Equatable, Sendable {

        public var olderPeriod: OlderPeriodState
        /// さらに前の家事を読み込んだ回数。末尾が表示されたままなら、UIが続けて読み込むために使う
        public var olderPeriodLoadCount: Int

        public init(olderPeriod: OlderPeriodState = .idle, olderPeriodLoadCount: Int = 0) {
            self.olderPeriod = olderPeriod
            self.olderPeriodLoadCount = olderPeriodLoadCount
        }

    }

    public enum Action: Equatable, Sendable {

        /// 日付・メンバー・ログイン中のアカウント・プランが変わった
        case contextChanged(Context)
        /// 家事の「完了にする」を押した
        case completeTapped(itemId: String)
        /// 完了にするハーフモーダルを下へスワイプして閉じた
        case completionDismissed
        /// 一覧の末尾が表示された
        case endAppeared

    }

    enum Message {

        case action(Action)
        /// さらに前の家事を読み込み終えた。読み込んだ件数で、失敗したら`nil`
        case olderPeriodFetched(count: Int?)

    }

    public private(set) var context: Context
    public private(set) var state = State()
    /// 出している、完了にするハーフモーダル
    public private(set) var completion: HouseworkCompleteViewModel?

    @ObservationIgnored private let houseworkListStore: HouseworkListStore
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let tasks: TaskTracker
    /// 完了にするシートを閉じた後に、完了の書き込みが失敗したときに呼ぶ。この一覧はエラーを出す場所を持たないので、親が出す
    @ObservationIgnored private let onCompletionFailed: @MainActor (DomainError) -> Void

    public init(
        context: Context,
        houseworkListStore: HouseworkListStore,
        calendar: Calendar,
        tasks: TaskTracker,
        onCompletionFailed: @escaping @MainActor (DomainError) -> Void
    ) {
        self.context = context
        self.houseworkListStore = houseworkListStore
        self.calendar = calendar
        self.tasks = tasks
        self.onCompletionFailed = onCompletionFailed
    }

    /// 昨日以前の未完了の家事の一覧
    public var list: PastIncompleteHouseworkList {
        .make(storedAllItems: houseworkListStore.items, now: context.now, calendar: calendar)
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

private extension PastIncompleteHouseworkViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .olderPeriodFetched(count):
            switch count {
            case 0:
                state.olderPeriod = .reachedEnd

            case .some:
                state.olderPeriod = .idle
                state.olderPeriodLoadCount += 1

            case .none:
                // 失敗したときは、次に末尾が表示されたときにやり直す
                state.olderPeriod = .idle
            }
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case let .contextChanged(context):
            self.context = context

        case let .completeTapped(itemId):
            // 別の家事のシートを出している間は受け付けない
            guard completion == nil,
                  let item = list.sections.lazy.flatMap(\.items).first(where: { $0.id == itemId }) else { return }
            presentCompletion(for: item)

        case .completionDismissed:
            guard completion != nil else { return }
            closeCompletion()

        case .endAppeared:
            fetchOlderPeriodIfNeeded()
        }
    }

    /// プレミアムでは、一覧の末尾が表示されたら取得済みの期間より前を読み込む
    ///
    /// 無料プランは閲覧できる期間をすべて起動時に取得しているため読み込まない。
    func fetchOlderPeriodIfNeeded() {
        guard context.storagePolicy == .premium,
              state.olderPeriod == .idle,
              let cohabitantId = context.account.cohabitantId else { return }

        state.olderPeriod = .loading
        let houseworkListStore = houseworkListStore
        tasks.run {
            let count = await houseworkListStore.fetchOlderPeriod(cohabitantId: cohabitantId)
            self.update(.olderPeriodFetched(count: count))
        }
    }

    func presentCompletion(for item: HouseworkBoardItem) {
        completion = HouseworkCompleteViewModel(
            item: item,
            step: .dashboard,
            members: context.members,
            account: context.account,
            houseworkListStore: houseworkListStore,
            tasks: tasks,
            onFinish: { [weak self] outcome in
                // 閉じた後に完了が失敗したら、出す場所を持つ親（ダッシュボード）へ渡す。シートはもう閉じている
                if case let .failed(error) = outcome {
                    self?.onCompletionFailed(error)
                    return
                }
                self?.closeCompletion()
            }
        )
    }

    func closeCompletion() {
        completion?.close()
        completion = nil
    }

}
