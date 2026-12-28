//
//  Scenario+CohabitantJoin.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let cohabitantJoin = Scenario(
        name: "join",
        summary: "招待リンクからグループに参加する画面を開いた状態。はなこさんの招待で、参加すると新しいメンバーになる",
        root: .cohabitantJoin(.init())
    )

    static let cohabitantJoinAlreadyMember = Scenario(
        name: "join-already-member",
        summary: "joinと同じ画面。開いたのは自分のグループの招待リンクで、参加してもすでにメンバーになっている",
        root: .cohabitantJoin(.init(joinResult: .success(.init(cohabitantId: joinedCohabitantId, isNewMember: false))))
    )

    static let cohabitantJoinExpired = Scenario(
        name: "join-expired",
        summary: "招待リンクの有効期限が切れていて、招待の概要を取得できない",
        root: .cohabitantJoin(.init(summary: .failure(.expired)))
    )

    static let cohabitantJoinOffline = Scenario(
        name: "join-offline",
        summary: "joinと同じ画面（招待の概要は取得済み）。参加しようとすると、端末がオフラインと分かっていて関数を呼ばずに止まる",
        root: .cohabitantJoin(.init()),
        isOffline: true
    )

    static let cohabitantJoinFails = Scenario(
        name: "join-fails",
        summary: "joinと同じ画面。参加しようとすると、すでに別のグループに入っていて参加できない",
        root: .cohabitantJoin(.init(joinResult: .failure(.alreadyJoined)))
    )

}

/// 招待リンクからグループに参加する画面のシナリオの始め方
public struct CohabitantJoinSetup: Sendable {

    /// 招待の概要の取得の結果
    var summary: Result<CohabitantInvitationSummary, CohabitantInvitationError> = .success(.init(
        inviterName: "はなこ",
        expiresAt: Scenario.now.addingTimeInterval(60 * 60 * 24)
    ))
    /// 参加の結果
    var joinResult: Result<CohabitantJoinResult, CohabitantInvitationError> = .success(.init(
        cohabitantId: Scenario.joinedCohabitantId,
        isNewMember: true
    ))

}

extension Scenario {

    /// 参加するグループのID
    static let joinedCohabitantId = "invited-cohabitant"

    /// 招待リンクからグループに参加する画面を開く元の画面を一番下にし、参加の画面を開いた状態から始める
    ///
    /// 本人はまだどのグループにも入っていない
    @MainActor
    func makeCohabitantJoinRoot(_ setup: CohabitantJoinSetup, tasks: TaskTracker) -> AgentSession.Root {
        let backend = FixtureCohabitantInvitationBackend(
            summary: setup.summary,
            joinResult: setup.joinResult,
            networkStatusClient: networkStatusClient
        )
        let notJoinedAccount = Account(id: Self.account.id, userName: Self.account.userName, cohabitantId: nil)
        let host = FixtureCohabitantJoinHost(
            token: "invitation-token",
            accountStore: AccountStore(account: notJoinedAccount),
            cohabitantInvitationClient: backend.client,
            tasks: tasks
        )
        host.openJoin()
        return .cohabitantJoin(host)
    }

}
