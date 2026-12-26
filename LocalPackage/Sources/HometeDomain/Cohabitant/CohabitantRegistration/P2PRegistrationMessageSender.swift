//
//  P2PRegistrationMessageSender.swift
//  LocalPackage
//

/// 登録メッセージを、張ったP2Pセッションで送る
@MainActor
public struct P2PRegistrationMessageSender: CohabitantRegistrationMessageSender {

    private let connection: any P2PSessionConnection

    public init(connection: any P2PSessionConnection) {
        self.connection = connection
    }

    public func send(_ message: CohabitantRegistrationMessage, to peers: Set<CohabitantRegistrationPeerID>) throws {
        try connection.send(message.encodedData(), to: peers)
    }

}
