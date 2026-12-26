//
//  P2PSessionClient.swift
//  LocalPackage
//

import Foundation

/// 近くの端末とP2Pでつなぐセッションを張るClient
///
/// 画面ごとにセッションを張る（アプリ全体で共有しない）。実体はMultipeerConnectivityを使い、HometeInfrastructureに置く。
/// 境界の考え方は doc/adr/0084 を参照
public struct P2PSessionClient: Sendable {

    /// セッションを張る
    /// - Parameter userName: 相手の一覧に出す自分の名前。ピアIDの表示名の元になる
    public let makeSession: @MainActor @Sendable (_ userName: String) -> any P2PSessionConnection

    public init(makeSession: @escaping @MainActor @Sendable (_ userName: String) -> any P2PSessionConnection) {
        self.makeSession = makeSession
    }

}

public extension P2PSessionClient {

    /// 何ともつながらないセッションを張る
    static let previewValue = P2PSessionClient { userName in
        IdleP2PSessionConnection(myPeerID: .make(userName: userName, uniqueId: "preview"))
    }

}

/// 張ったP2Pセッション
///
/// 探すのを始めると近くの端末を見つけてつなぎ、つながった・切れた・受け取ったを`events`に流す。
/// `stop()`で切断し、`events`も終わる
@MainActor
public protocol P2PSessionConnection: AnyObject {

    /// 自分のピアID。セッションを張った時点で決まる
    var myPeerID: CohabitantRegistrationPeerID { get }
    /// つながった・切れた・受け取ったの出来事。`stop()`で終わる
    var events: AsyncStream<P2PSessionEvent> { get }

    /// 近くの端末を探し、見つけた端末とつなぐ。相手からの接続も受け入れる
    func startScan()
    /// 探すのをやめる。つながっている端末とは切れない
    func finishScan()
    /// つながっている端末のうち、宛先に含まれるものへ送る
    /// - Note: 宛先がもうつながっていなければ送らない。送信に失敗するとセッションを切ってエラーを投げる
    func send(_ data: Data, to peers: Set<CohabitantRegistrationPeerID>) throws
    /// 切断して、`events`を終える
    func stop()

}

/// P2Pセッションの出来事
public enum P2PSessionEvent: Equatable, Sendable {

    case connected(CohabitantRegistrationPeerID)
    case disconnected(CohabitantRegistrationPeerID)
    case received(Data, from: CohabitantRegistrationPeerID)

}

/// 何ともつながらないセッション（プレビュー用）
@MainActor
final class IdleP2PSessionConnection: P2PSessionConnection {

    let myPeerID: CohabitantRegistrationPeerID
    let events: AsyncStream<P2PSessionEvent>
    private let continuation: AsyncStream<P2PSessionEvent>.Continuation

    init(myPeerID: CohabitantRegistrationPeerID) {
        self.myPeerID = myPeerID
        (events, continuation) = AsyncStream.makeStream()
    }

    func startScan() {}

    func finishScan() {}

    func send(_: Data, to _: Set<CohabitantRegistrationPeerID>) throws {}

    func stop() {
        continuation.finish()
    }

}
