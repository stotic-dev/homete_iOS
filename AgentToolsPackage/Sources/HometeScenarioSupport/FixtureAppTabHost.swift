//
//  FixtureAppTabHost.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain
import HometeIntrospection

/// ログイン後のタブの画面（iOSの`AppTabView`）の代役
///
/// タブの選択と、招待リンクの参加画面を出すかは`AppTabViewModel`が決める。代役は、iOSの`TabView`と同じくタブの中身を
/// 初めて選んだときに作って持ち続け、`fullScreenCover`と同じく、招待のトークンが届いたら参加画面を作り、閉じたら手放す
@MainActor
final class FixtureAppTabHost: AppTabHosting {

    /// タブの中身を作る。`hasCohabitant`はグループに参加しているか
    typealias MakeTabRoot = @MainActor (TabType, _ hasCohabitant: Bool) -> AgentSession.Root

    let tab: AppTabViewModel
    private(set) var join: CohabitantJoinViewModel?

    private let pendingInvitationStore: PendingInvitationStore
    private let accountStore: AccountStore
    private let cohabitantInvitationClient: CohabitantInvitationClient
    private let makeTabRoot: MakeTabRoot
    private let tasks: TaskTracker
    private var hasCohabitant: Bool
    private var tabRoots: [TabType: AgentSession.Root] = [:]

    /// - Parameters:
    ///   - pendingInvitationStore: 招待リンクのトークンを持つStore。iOSと同じく、オンボーディングと共有する
    ///   - accountStore: 参加できたら、グループのIDを入れるアカウントのStore
    init(
        context: LoginContext,
        pendingInvitationStore: PendingInvitationStore,
        accountStore: AccountStore,
        cohabitantInvitationClient: CohabitantInvitationClient,
        makeTabRoot: @escaping MakeTabRoot,
        tasks: TaskTracker
    ) {
        tab = AppTabViewModel(pendingInvitationStore: pendingInvitationStore, pendingRouteStore: PendingRouteStore())
        self.pendingInvitationStore = pendingInvitationStore
        self.accountStore = accountStore
        self.cohabitantInvitationClient = cohabitantInvitationClient
        self.makeTabRoot = makeTabRoot
        self.tasks = tasks
        hasCohabitant = context.hasCohabitant
        // 出したタブの中身はすぐ作り、読み込みを始める（操作の後の`settle()`で待てるように）
        _ = tabRoot(tab.state.selectedTab)
        // iOSでは、招待リンクを開いてからログインしても、ホームに入ったときに参加画面を出す
        syncJoin()
    }

    func tabRoot(_ tab: TabType) -> AgentSession.Root {
        if let root = tabRoots[tab] {
            return root
        }
        let root = makeTabRoot(tab, hasCohabitant)
        tabRoots[tab] = root
        return root
    }

    func madeTabRoot(_ tab: TabType) -> AgentSession.Root? {
        tabRoots[tab]
    }

    func openInvitationLink() {
        pendingInvitationStore.store(Scenario.invitationToken)
        syncJoin()
    }

    /// ログイン状態が変わった。グループに参加した・抜けたら、iOSでホームの中身が登録済み・未登録の画面に入れ替わるのと同じく、タブの中身を作り直す
    func update(_ context: LoginContext) {
        guard context.hasCohabitant != hasCohabitant else { return }
        hasCohabitant = context.hasCohabitant
        tabRoots = [:]
        _ = tabRoot(tab.state.selectedTab)
    }

}

private extension FixtureAppTabHost {

    func syncJoin() {
        guard join == nil, let token = tab.state.cohabitantJoinToken else { return }
        let join = CohabitantJoinViewModel(
            token: token,
            cohabitantInvitationClient: cohabitantInvitationClient,
            analyticsClient: .init(),
            accountStore: accountStore,
            tasks: tasks,
            onClose: { [weak self] in
                self?.closeJoin()
            }
        )
        self.join = join
        // iOSでは、全画面が出たときに`.task`で招待の概要を取得する
        tasks.run {
            await join.appear()
        }
    }

    /// iOSでは`fullScreenCover`を閉じると、AppTabViewが`.cohabitantJoinDismissed`を送る
    func closeJoin() {
        join = nil
        tab.send(.cohabitantJoinDismissed)
    }

}
