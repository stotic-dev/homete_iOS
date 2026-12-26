//
//  AnnouncementListViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// お知らせの一覧（ダッシュボードのベルから開くシート）の状態と操作
///
/// iOSの`AnnouncementListScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// お知らせの正は`AnnouncementStore`で、`announcementState`はその写し。
/// 未読のドットを出すお知らせ（`state.unreadIds`）と、開いている詳細（`state.detail`）はこのViewModelを唯一の正にする。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集める。
@MainActor
@Observable
public final class AnnouncementListViewModel {

    public struct State: Equatable, Sendable {

        /// 未読のドットを出すお知らせのID
        ///
        /// 開いた瞬間に既読にするため、`isUnread`をそのまま使うと取り直したときにドットが消え、どれが新しいか分からなくなる。
        /// 開いている間に見えた未読を覚えておき、詳細を開くか一覧を閉じるまでドットを出し続ける。
        public var unreadIds: Set<String>
        /// 開いているお知らせの詳細。一覧だけを出していれば`nil`
        public var detail: Announcement?

        public init(unreadIds: Set<String> = [], detail: Announcement? = nil) {
            self.unreadIds = unreadIds
            self.detail = detail
        }

    }

    public enum Action: Equatable, Sendable {

        /// 一覧が出た
        case appeared
        /// `AnnouncementStore`のお知らせが変わった（一覧の外で取り直したときも含む）
        case announcementsChanged
        /// 一覧を下へ引っ張って取り直した
        case refreshPulled
        /// 取得に失敗したときの「再読み込み」を押した
        case retryTapped
        /// お知らせを押した
        case announcementTapped(id: String)
        /// 詳細から戻った
        case detailDismissed
        /// 閉じるボタンを押した
        case closeTapped
        /// 一覧を閉じた（下へスワイプして閉じたときも含む）。詳細をpushしたときなど、一時的に覆われただけでは送らない
        case dismissed

    }

    enum Message {

        case action(Action)
        /// 取り直し終えた
        case refreshed

    }

    public private(set) var state = State()
    /// 一覧を閉じたか（閉じるボタン・スワイプのどちらでも）。閉じたあとに届いたお知らせは既読にしない
    public private(set) var isClosed = false

    @ObservationIgnored private let announcementStore: AnnouncementStore
    @ObservationIgnored private let tasks: TaskTracker
    /// 閉じるボタンを押したときに、一覧を出している親へ伝える。閉じたら手放す
    @ObservationIgnored private var onClose: (@MainActor () -> Void)?

    /// - Parameter onClose: 閉じるボタンを押したときに、一覧を出している親へ伝える
    public init(
        announcementStore: AnnouncementStore,
        tasks: TaskTracker,
        onClose: @escaping @MainActor () -> Void
    ) {
        self.announcementStore = announcementStore
        self.tasks = tasks
        self.onClose = onClose
    }

    /// お知らせの一覧・取得の状態
    public var announcementState: AnnouncementState {
        announcementStore.state
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 一覧を下へ引っ張ったときに取り直す。取り直し終えるまで待つ
    ///
    /// SwiftUIの`refreshable`は渡した処理が終わるまで引っ張った表示を出すため、`send(.refreshPulled)`の代わりに使う
    public func pullToRefresh() async {
        await announcementStore.refresh()
        update(.refreshed)
    }

}

private extension AnnouncementListViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case .refreshed:
            // 一覧の外での変化を伝える`announcementsChanged`とは別に、ここで取り直した結果も反映する
            applyAnnouncements()
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case .appeared:
            // 取得済みの内容でもすぐに既読にする
            applyAnnouncements()
            refresh()

        case .announcementsChanged:
            applyAnnouncements()

        case .refreshPulled, .retryTapped:
            refresh()

        case let .announcementTapped(id):
            guard state.detail == nil,
                  let announcement = announcementStore.state.announcements.first(where: { $0.id == id }) else { return }
            // 詳細で読んだので、一覧に戻ったときにはドットを出さない
            state.unreadIds.remove(id)
            state.detail = announcement

        case .detailDismissed:
            state.detail = nil

        case .closeTapped:
            guard !isClosed else { return }
            isClosed = true
            let onClose = onClose
            self.onClose = nil
            onClose?()

        case .dismissed:
            isClosed = true
            onClose = nil
        }
    }

    func refresh() {
        tasks.run {
            await self.pullToRefresh()
        }
    }

    /// 見えている未読を覚えてから、一覧を既読にする
    ///
    /// 既読にするのは一覧を出している間だけ。取得中に閉じたあとに届いたお知らせは、見ていないので未読のまま残す
    func applyAnnouncements() {
        guard !isClosed else { return }
        // 既読にすると判定が変わるため、既読にする前に見ておく
        let unreadIds = announcementStore.state.announcements.filter(announcementStore.isUnread).map(\.id)
        state.unreadIds.formUnion(unreadIds)
        let announcementStore = announcementStore
        tasks.run {
            await announcementStore.markListRead()
        }
    }

}
