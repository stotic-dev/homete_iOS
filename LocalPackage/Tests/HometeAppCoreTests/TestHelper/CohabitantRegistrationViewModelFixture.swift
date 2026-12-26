//
//  CohabitantRegistrationViewModelFixture.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain

/// 自分のアカウント。まだグループに入っていない
let cohabitantRegistrationAccount = Account(id: "accountId", userName: "たろう", cohabitantId: nil)
/// 張ったセッションの自分のピアID。相手よりも小さいので、自分がリーダーになる
let cohabitantRegistrationMyPeerID = CohabitantRegistrationPeerID(displayName: "たろう_me")
/// 近くにいる相手のピアID
let cohabitantRegistrationPeerID = CohabitantRegistrationPeerID(displayName: "はなこ_peer")

/// 発行する招待
let cohabitantRegistrationInvitation = CohabitantInvitation(
    token: "issuedToken",
    cohabitantId: nil,
    expiresAt: Date(timeIntervalSince1970: 1_800_000_000)
)

/// P2P登録の画面のテストで使う、外部との境界（Client）を差し替えた依存
@MainActor
struct CohabitantRegistrationViewModelFixture {

    struct Setup {

        /// 入口のアカウントの取り直しに失敗させるときのエラー
        var reloadError: (any Error)?
        /// 招待の発行に失敗させるときのエラー
        var issueError: (any Error)?
        /// セッションでの送信に失敗させるときのエラー
        var sendError: (any Error)?

    }

    let tasks = TaskTracker()
    let events: TestBox<[AnalyticsEvent]>
    /// 端末に保存した、送った招待
    let savedInvitations: TestBox<[SentCohabitantInvitation]>
    /// 張ったセッション。張った順
    let sessions: TestBox<[FakeP2PSessionConnection]>
    let dependencies: CohabitantRegistrationDependencies

    /// 最後に張ったセッション
    var connection: FakeP2PSessionConnection? {
        sessions.value.last
    }

    init(_ setup: Setup = .init()) {
        let events = TestBox(value: [AnalyticsEvent]())
        let savedInvitations = TestBox(value: [SentCohabitantInvitation]())
        let sessions = TestBox(value: [FakeP2PSessionConnection]())
        dependencies = .init(
            analyticsClient: .init(log: { events.value.append($0) }),
            cohabitantInvitationClient: .init(issue: {
                if let error = setup.issueError {
                    throw error
                }
                return cohabitantRegistrationInvitation
            }),
            p2pSessionClient: .init { _, onEvent in
                let connection = FakeP2PSessionConnection(
                    myPeerID: cohabitantRegistrationMyPeerID,
                    sendError: setup.sendError,
                    onEvent: onEvent
                )
                sessions.value.append(connection)
                return connection
            },
            isInvitationAvailable: true,
            accountStore: AccountStore(
                accountInfoClient: .init(fetch: { _ in
                    if let error = setup.reloadError {
                        throw error
                    }
                    return cohabitantRegistrationAccount
                }),
                account: cohabitantRegistrationAccount
            ),
            sentInvitationStore: SentInvitationStore(
                sentInvitationClient: .init(save: { savedInvitations.value.append($0) })
            )
        )
        self.events = events
        self.savedInvitations = savedInvitations
        self.sessions = sessions
    }

    func makeSUT() -> CohabitantRegistrationViewModel {
        CohabitantRegistrationViewModel(
            account: cohabitantRegistrationAccount,
            dependencies: dependencies,
            tasks: tasks
        )
    }

    /// 画面を出し、アカウントを確かめてセッションを張るところまで進める
    func makeSessionStartedSUT() async -> CohabitantRegistrationViewModel {
        let sut = makeSUT()
        sut.send(.appeared)
        await tasks.waitUntilIdle()
        events.value = []
        return sut
    }

}

/// 届いた出来事を、テストから好きな順に起こせるセッション
@MainActor
final class FakeP2PSessionConnection: P2PSessionConnection {

    enum Call: Equatable {

        case startScan
        case finishScan
        /// 送ったメッセージ。解読できなければnil
        case send(CohabitantRegistrationMessage?, to: Set<CohabitantRegistrationPeerID>)
        case stop

    }

    let myPeerID: CohabitantRegistrationPeerID
    private(set) var calls: [Call] = []
    private let sendError: (any Error)?
    private var onEvent: P2PSessionClient.EventHandler?

    init(
        myPeerID: CohabitantRegistrationPeerID,
        sendError: (any Error)?,
        onEvent: @escaping P2PSessionClient.EventHandler
    ) {
        self.myPeerID = myPeerID
        self.sendError = sendError
        self.onEvent = onEvent
    }

    /// 相手とつながった・切れた・受け取ったを起こす。止めた後は届けない
    func deliver(_ event: P2PSessionEvent) {
        onEvent?(event)
    }

    /// 相手からメッセージを受け取ったことにする
    func receive(_ message: CohabitantRegistrationMessage, from peer: CohabitantRegistrationPeerID) {
        deliver(.received(message.encodedData(), from: peer))
    }

    func startScan() {
        calls.append(.startScan)
    }

    func finishScan() {
        calls.append(.finishScan)
    }

    func send(_ data: Data, to peers: Set<CohabitantRegistrationPeerID>) throws {
        if let sendError {
            throw sendError
        }
        calls.append(.send(CohabitantRegistrationMessage(data), to: peers))
    }

    func stop() {
        calls.append(.stop)
        onEvent = nil
    }

}
