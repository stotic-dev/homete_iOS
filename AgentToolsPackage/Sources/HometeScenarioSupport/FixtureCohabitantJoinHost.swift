//
//  FixtureCohabitantJoinHost.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain
import HometeIntrospection

/// 招待リンクからグループに参加する画面を開く元の画面の代役
///
/// iOSの`AppTabView`が招待リンクを受けてシートを出し、閉じたらシートを片付けるのと同じことをする
@MainActor
public final class FixtureCohabitantJoinHost: CohabitantJoinHosting {

    public let accountStore: AccountStore
    public private(set) var join: CohabitantJoinViewModel?
    private let token: String
    private let cohabitantInvitationClient: CohabitantInvitationClient
    private let tasks: TaskTracker

    init(
        token: String,
        accountStore: AccountStore,
        cohabitantInvitationClient: CohabitantInvitationClient,
        tasks: TaskTracker
    ) {
        self.token = token
        self.accountStore = accountStore
        self.cohabitantInvitationClient = cohabitantInvitationClient
        self.tasks = tasks
    }

    public func openJoin() {
        guard join == nil else { return }
        let join = CohabitantJoinViewModel(
            token: token,
            cohabitantInvitationClient: cohabitantInvitationClient,
            analyticsClient: .init(),
            accountStore: accountStore,
            tasks: tasks,
            onClose: { [weak self] in
                self?.join = nil
            }
        )
        self.join = join
        // iOSでは、シートが出たときに`.task`で招待の概要を取得する
        tasks.run {
            await join.appear()
        }
    }

    public func dismissJoin() {
        join = nil
    }

}
