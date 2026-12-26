//
//  FixtureP2PBackend.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// P2P登録のシナリオで、相手の端末の振る舞い
public struct P2PRegistrationSetup: Sendable {

    /// 自分が「登録を開始する」で確定したときに、相手がすること
    public enum PartnerReply: Sendable {
        /// 相手も登録を開始する
        case confirms
        /// 相手は確認でキャンセルする
        case cancels
        /// 相手との接続が切れる
        case leaves
    }

    /// 相手の名前。自分（`Scenario.account`のユーザー名）より前に並ぶ名前なら、相手がリーダーになる
    let partnerName: String
    let partnerReply: PartnerReply
    /// 自分の端末からの送信を失敗させるか
    let sendFails: Bool
    /// 相手の招待で自分がグループに参加するのを失敗させるか（相手がリーダーのとき）
    let joinFails: Bool

    public init(
        partnerName: String = "はなこ",
        partnerReply: PartnerReply = .confirms,
        sendFails: Bool = false,
        joinFails: Bool = false
    ) {
        self.partnerName = partnerName
        self.partnerReply = partnerReply
        self.sendFails = sendFails
        self.joinFails = joinFails
    }

}

/// P2P登録のシナリオの、近くの相手の端末とMultipeerConnectivity・招待のFunctionsの代わり
///
/// 相手の端末は、アプリと同じ状態機械（`CohabitantRegistrationStateMachine`）をもう1つ動かして演じる。
/// 自分が探し始めると相手が見つかってつながり、自分が確定すると相手は`P2PRegistrationSetup.partnerReply`のとおりに返す。
/// 相手への送信・相手からの受信は端末の間を渡る分だけ遅らせ（追跡付きの処理で届ける）、`settle()`で届ききるのを待てるようにする。
/// 呼ばれるのはMainActorのViewModelからだけ
@MainActor
final class FixtureP2PBackend {

    /// 招待で入るグループのID
    nonisolated static let cohabitantId = "p2p-cohabitant"
    /// 自分が発行する招待のトークン
    nonisolated static let ownInvitationToken = "own-invitation"
    /// 相手が発行する招待のトークン
    nonisolated static let partnerInvitationToken = "partner-invitation"

    let ownPeerID: CohabitantRegistrationPeerID
    let partnerPeerID: CohabitantRegistrationPeerID
    /// 相手の端末の登録の状態
    private(set) var partnerState = CohabitantRegistrationState()
    /// 自分のアカウントがサーバー上でグループに入ったか
    private(set) var isOwnAccountJoined = false

    private let setup: P2PRegistrationSetup
    private let partnerStateMachine: CohabitantRegistrationStateMachine
    private let tasks: TaskTracker
    private var connection: FixtureP2PSessionConnection?

    init(setup: P2PRegistrationSetup, ownUserName: String, tasks: TaskTracker) {
        self.setup = setup
        self.tasks = tasks
        ownPeerID = .make(userName: ownUserName, uniqueId: "own")
        partnerPeerID = .make(userName: setup.partnerName, uniqueId: "partner")
        partnerStateMachine = .init(myPeerID: partnerPeerID)
    }

    var p2pSessionClient: P2PSessionClient {
        P2PSessionClient { [self] _, onEvent in
            let connection = FixtureP2PSessionConnection(backend: self, onEvent: onEvent)
            self.connection = connection
            return connection
        }
    }

    /// 自分の端末の招待のFunctions。発行（自分がリーダー）と、相手の招待での参加（相手がリーダー）
    var cohabitantInvitationClient: CohabitantInvitationClient {
        CohabitantInvitationClient(
            issue: {
                .init(
                    token: Self.ownInvitationToken,
                    cohabitantId: nil,
                    expiresAt: Scenario.now.addingTimeInterval(60 * 60 * 24)
                )
            },
            join: { [self] token in
                try await self.join(token)
            }
        )
    }

    /// 自分のアカウントの取得。相手が自分の招待で参加したら、サーバーがグループのIDを書き込んでいる
    var accountInfoClient: AccountInfoClient {
        AccountInfoClient(fetch: { [self] _ in
            await self.ownAccount()
        })
    }

    /// 自分の端末の時計が1秒進んだ。相手の端末でも、役割の通知を送り直す
    func tick() {
        dispatchToPartner(.tick)
    }

}

// MARK: - 自分の端末との間

extension FixtureP2PBackend {

    func startScan() {
        // 互いに探していれば見つかってつながる。相手はずっと探している
        guard partnerState.connectedPeers.isEmpty else { return }
        connect()
    }

    /// 相手に届くのは、端末の間を渡った後
    /// - Note: 実体と同じく、送信に失敗したらセッションを切る。切れたことは、両方の端末に後から届く
    func send(_ data: Data, to peers: Set<CohabitantRegistrationPeerID>) throws {
        if setup.sendFails {
            tasks.run {
                self.connection?.deliver(.disconnected(self.partnerPeerID))
                self.dispatchToPartner(.peersChanged([]))
            }
            throw DomainError.other
        }
        guard peers.contains(partnerPeerID), let message = CohabitantRegistrationMessage(data) else { return }
        tasks.run {
            self.receiveFromOwn(message)
        }
    }

    func disconnect() {
        dispatchToPartner(.peersChanged([]))
        connection = nil
    }

}

private extension FixtureP2PBackend {

    func connect() {
        // 前の登録の途中で切れたときに相手の端末に出たアラート（接続エラーなど）は、相手が閉じてから探し直している。
        // 閉じると、相手の端末もメンバーの選び直しに戻る
        if partnerState.alert != nil {
            dispatchToPartner(.userDismissedAlert)
        }
        connection?.deliver(.connected(partnerPeerID))
        dispatchToPartner(.peersChanged([ownPeerID]))
    }

    func receiveFromOwn(_ message: CohabitantRegistrationMessage) {
        guard !partnerState.connectedPeers.isEmpty else { return }
        dispatchToPartner(.received(message, from: ownPeerID))
        // 自分の確定を受け取ったら、相手も決めたとおりに返す
        guard case let .fixedMember(isOK) = message.type, isOK else { return }
        replyToOwnConfirmation()
    }

    func replyToOwnConfirmation() {
        switch setup.partnerReply {
        case .confirms:
            dispatchToPartner(.userConfirmedMembers(isOK: true))

        case .cancels:
            dispatchToPartner(.userConfirmedMembers(isOK: false))

        case .leaves:
            connection?.deliver(.disconnected(partnerPeerID))
            dispatchToPartner(.peersChanged([]))
        }
    }

    /// 相手の端末の状態機械に流し、返ってきた外部I/Oを相手の端末で行う
    func dispatchToPartner(_ event: CohabitantRegistrationEvent) {
        let effects = partnerStateMachine.reduce(&partnerState, event)
        for effect in effects {
            performOnPartner(effect)
        }
    }

    func performOnPartner(_ effect: CohabitantRegistrationEffect) {
        switch effect {
        case let .send(message, peers):
            guard peers.contains(ownPeerID) else { return }
            // 自分に届くのは、端末の間を渡った後
            tasks.run {
                self.connection?.deliver(.received(message.encodedData(), from: self.partnerPeerID))
            }

        case .issueInvitation:
            dispatchToPartner(.invitationIssued(token: Self.partnerInvitationToken))

        case let .joinCohabitant(token):
            // 自分が発行した招待で、相手がグループに参加する。サーバーは自分のアカウントにもグループのIDを書き込む
            guard token == Self.ownInvitationToken else {
                dispatchToPartner(.cohabitantJoinFailed)
                return
            }
            isOwnAccountJoined = true
            dispatchToPartner(.cohabitantJoined)

        case .reloadAccount:
            dispatchToPartner(.cohabitantJoined)

        case .log:
            break
        }
    }

    func join(_ token: String) throws -> CohabitantJoinResult {
        guard !setup.joinFails, token == Self.partnerInvitationToken else {
            throw CohabitantInvitationError.alreadyJoined
        }
        isOwnAccountJoined = true
        return .init(cohabitantId: Self.cohabitantId, isNewMember: true)
    }

    func ownAccount() -> Account {
        let account = Scenario.account
        return Account(
            id: account.id,
            userName: account.userName,
            cohabitantId: isOwnAccountJoined ? Self.cohabitantId : nil
        )
    }

}

/// 自分の端末で張ったセッション。相手の端末（`FixtureP2PBackend`）とつなぐ
@MainActor
final class FixtureP2PSessionConnection: P2PSessionConnection {

    var myPeerID: CohabitantRegistrationPeerID {
        backend.ownPeerID
    }

    private let backend: FixtureP2PBackend
    private var onEvent: P2PSessionClient.EventHandler?

    init(backend: FixtureP2PBackend, onEvent: @escaping P2PSessionClient.EventHandler) {
        self.backend = backend
        self.onEvent = onEvent
    }

    func deliver(_ event: P2PSessionEvent) {
        onEvent?(event)
    }

    func startScan() {
        backend.startScan()
    }

    func finishScan() {}

    func send(_ data: Data, to peers: Set<CohabitantRegistrationPeerID>) throws {
        try backend.send(data, to: peers)
    }

    func stop() {
        onEvent = nil
        backend.disconnect()
    }

}
