//
//  P2PSession.swift
//  LocalPackage
//

import HometeDomain
import HometeDomainUI
import SwiftUI

/// 画面を出している間だけP2Pセッションを張り、つながっている相手と受け取ったデータを子のViewへ流すView
///
/// セッションは`P2PSessionClient`が張る（実体はMultipeerConnectivity。doc/adr/0084）
struct P2PSession<Content: View>: View {

    @Environment(\.appDependencies.p2pSessionClient) var p2pSessionClient

    @State var connection: (any P2PSessionConnection)?
    @State var connectedPeers: Set<CohabitantRegistrationPeerID> = []
    @State var receivedData: P2PSessionReceiveData?

    let displayName: String
    let content: (any P2PSessionConnection) -> Content

    init(displayName: String, @ViewBuilder content: @escaping (any P2PSessionConnection) -> Content) {
        self.displayName = displayName
        self.content = content
    }

    var body: some View {
        ZStack {
            if let connection {
                content(connection)
            }
        }
        .environment(\.connectedPeers, connectedPeers)
        .environment(\.p2pSessionReceiveData, receivedData)
        .onAppear {
            guard connection == nil else { return }
            connection = p2pSessionClient.makeSession(displayName) { event in
                receive(event)
            }
        }
        .onDisappear {
            connection?.stop()
            connection = nil
        }
    }

    private func receive(_ event: P2PSessionEvent) {
        switch event {
        case let .connected(peerID):
            connectedPeers.insert(peerID)

        case let .disconnected(peerID):
            connectedPeers.remove(peerID)

        case let .received(data, sender):
            receivedData = .init(id: UUID(), sender: sender, body: data)
        }
        print("\(#file) event: \(event), connectedPeers: \(connectedPeers)")
    }

}
