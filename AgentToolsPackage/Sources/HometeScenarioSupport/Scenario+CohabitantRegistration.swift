//
//  Scenario+CohabitantRegistration.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let p2pRegistration = Scenario(
        name: "p2p-registration",
        summary: "近くの相手とP2Pで登録する画面を開いた状態。探し始めると、はなこさんの端末が見つかってつながる。登録を開始すると相手も開始し、自分がリーダーになって招待を配る",
        root: .cohabitantRegistration(.init())
    )

    static let p2pRegistrationFollower = Scenario(
        name: "p2p-registration-follower",
        summary: "p2p-registrationと同じ。相手があいこさんで、相手がリーダーになり、自分は相手の招待でグループに参加する",
        root: .cohabitantRegistration(.init(partnerName: "あいこ"))
    )

    static let p2pRegistrationPartnerCancels = Scenario(
        name: "p2p-registration-partner-cancels",
        summary: "p2p-registrationと同じ。登録を開始すると、相手は確認でキャンセルする",
        root: .cohabitantRegistration(.init(partnerReply: .cancels))
    )

    static let p2pRegistrationPartnerLeaves = Scenario(
        name: "p2p-registration-partner-leaves",
        summary: "p2p-registrationと同じ。登録を開始すると、相手との接続が切れる",
        root: .cohabitantRegistration(.init(partnerReply: .leaves))
    )

    static let p2pRegistrationSendFails = Scenario(
        name: "p2p-registration-send-fails",
        summary: "p2p-registrationと同じ。相手への送信が失敗する",
        root: .cohabitantRegistration(.init(sendFails: true))
    )

    static let p2pRegistrationJoinFails = Scenario(
        name: "p2p-registration-join-fails",
        summary: "p2p-registration-followerと同じ。相手の招待でグループに参加しようとすると失敗する",
        root: .cohabitantRegistration(.init(partnerName: "あいこ", joinFails: true))
    )

}

extension Scenario {

    /// 近くの相手とP2Pで登録する画面を開く元の画面を一番下にし、登録の画面を開いた状態から始める
    ///
    /// 本人はまだどのグループにも入っていない
    @MainActor
    func makeCohabitantRegistrationRoot(_ setup: P2PRegistrationSetup, tasks: TaskTracker) -> AgentSession.Root {
        let backend = FixtureP2PBackend(setup: setup, ownUserName: Self.account.userName, tasks: tasks)
        let host = FixtureCohabitantRegistrationHost(
            backend: backend,
            sentInvitationStore: SentInvitationStore(),
            tasks: tasks
        )
        host.openRegistration()
        return .cohabitantRegistration(host)
    }

}
