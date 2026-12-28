//
//  P2PSessionDelegate.swift
//  InfraPackage
//
//  Created by 佐藤汰一 on 2025/08/27.
//

import HometeDomain
import MultipeerConnectivity

final class P2PSessionDelegate: NSObject, MCSessionDelegate {

    let eventStream: AsyncStream<P2PSessionEvent>
    private let continuation: AsyncStream<P2PSessionEvent>.Continuation

    override init() {
        let (eventStream, continuation) = AsyncStream<P2PSessionEvent>.makeStream()
        self.eventStream = eventStream
        self.continuation = continuation

        super.init()
    }

    func finish() {
        continuation.finish()
    }

    func session(_: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        // rawValue: 0=notConnected, 1=connecting, 2=connected
        print("did change session state: \(state.rawValue), peer: \(peerID.displayName)")
        if state == .connected {
            print("connected to: \(peerID.displayName)")
            continuation.yield(.connected(.init(displayName: peerID.displayName)))
        } else if state == .notConnected {
            print("disconnected to: \(peerID.displayName)")
            continuation.yield(.disconnected(.init(displayName: peerID.displayName)))
        }
    }

    func session(_: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        print("didReceive from: \(peerID.displayName), data: \(data)")
        continuation.yield(.received(data, from: .init(displayName: peerID.displayName)))
    }

    /// ...他のMCSessionDelegateメソッドは空実装...
    func session(
        _: MCSession,
        didReceive _: InputStream,
        withName _: String,
        fromPeer _: MCPeerID
    ) {}
    func session(
        _: MCSession,
        didStartReceivingResourceWithName _: String,
        fromPeer _: MCPeerID,
        with _: Progress
    ) {}
    func session(
        _: MCSession,
        didFinishReceivingResourceWithName _: String,
        fromPeer _: MCPeerID,
        at _: URL?,
        withError _: (any Error)?
    ) {}

}
