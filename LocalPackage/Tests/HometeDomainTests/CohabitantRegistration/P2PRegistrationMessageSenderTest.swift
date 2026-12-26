//
//  P2PRegistrationMessageSenderTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

@MainActor
struct P2PRegistrationMessageSenderTest {

    private static let peers: Set<CohabitantRegistrationPeerID> = [.init(displayName: "はなこ_peer")]

    @Test("登録メッセージを解読できるデータにして、宛先と一緒にセッションへ渡す")
    func send() throws {
        // Arrange
        let connection = RecordingP2PSessionConnection()
        let sut = P2PRegistrationMessageSender(connection: connection)
        let message = CohabitantRegistrationMessage(type: .shareInvitation(token: "token"))

        // Act
        try sut.send(message, to: Self.peers)

        // Assert
        let actual = connection.sent.map {
            SentMessage(message: CohabitantRegistrationMessage($0.data), peers: $0.peers)
        }
        #expect(actual == [.init(message: message, peers: Self.peers)])
    }

    @Test("セッションの送信が失敗したら、エラーを投げ直す")
    func send_failure() {
        // Arrange
        let connection = RecordingP2PSessionConnection(sendError: DomainError.noNetwork)
        let sut = P2PRegistrationMessageSender(connection: connection)

        // Act
        let error = #expect(throws: DomainError.self) {
            try sut.send(.init(type: .complete), to: Self.peers)
        }

        // Assert
        #expect(error == .noNetwork)
    }

}

private struct SentMessage: Equatable {

    let message: CohabitantRegistrationMessage?
    let peers: Set<CohabitantRegistrationPeerID>

}

/// 送ったデータを記録するセッション
@MainActor
private final class RecordingP2PSessionConnection: P2PSessionConnection {

    let myPeerID = CohabitantRegistrationPeerID(displayName: "たろう_me")
    let events = AsyncStream<P2PSessionEvent> { $0.finish() }
    private(set) var sent: [(data: Data, peers: Set<CohabitantRegistrationPeerID>)] = []
    private let sendError: (any Error)?

    init(sendError: (any Error)? = nil) {
        self.sendError = sendError
    }

    func startScan() {}

    func finishScan() {}

    func send(_ data: Data, to peers: Set<CohabitantRegistrationPeerID>) throws {
        if let sendError {
            throw sendError
        }
        sent.append((data, peers))
    }

    func stop() {}

}
