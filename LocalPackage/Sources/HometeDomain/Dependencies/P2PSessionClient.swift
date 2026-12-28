//
//  P2PSessionClient.swift
//  LocalPackage
//

import Foundation

/// 近くの端末とP2Pでつなぐセッションを張るClient
///
/// 画面ごとにセッションを張る（アプリ全体で共有しない）。実体はMultipeerConnectivityを使い、HometeInfrastructureに置く。
/// 出来事はメインアクターのハンドラで1つずつ届ける。CLI・行動テストのfixtureが、操作と同じ流れの中で出来事を届けられるようにするため。
/// 境界の考え方は doc/adr/0084 を参照
public struct P2PSessionClient: Sendable {

    /// つながった・切れた・受け取ったの出来事を受け取るハンドラ
    public typealias EventHandler = @MainActor (P2PSessionEvent) -> Void

    /// セッションを張る
    /// - Parameters:
    ///   - userName: 相手の一覧に出す自分の名前。ピアIDの表示名の元になる
    ///   - onEvent: 出来事を届ける先。届いた順に呼ぶ。`stop()`の後は呼ばない
    public let makeSession: @MainActor @Sendable (
        _ userName: String,
        _ onEvent: @escaping EventHandler
    ) -> any P2PSessionConnection

    public init(
        makeSession: @escaping @MainActor @Sendable (
            _ userName: String,
            _ onEvent: @escaping EventHandler
        ) -> any P2PSessionConnection
    ) {
        self.makeSession = makeSession
    }

}

public extension P2PSessionClient {

    /// 何ともつながらないセッションを張る
    static let previewValue = P2PSessionClient { userName, _ in
        IdleP2PSessionConnection(myPeerID: .make(userName: userName, uniqueId: "preview"))
    }

}

/// 張ったP2Pセッション
///
/// 探すのを始めると近くの端末を見つけてつなぎ、つながった・切れた・受け取ったを、張ったときのハンドラへ届ける。
/// `stop()`で切断し、ハンドラを手放す
@MainActor
public protocol P2PSessionConnection: AnyObject {

    /// 自分のピアID。セッションを張った時点で決まる
    var myPeerID: CohabitantRegistrationPeerID { get }

    /// 近くの端末を探し、見つけた端末とつなぐ。相手からの接続も受け入れる
    func startScan()
    /// 探すのをやめる。つながっている端末とは切れない
    func finishScan()
    /// つながっている端末のうち、宛先に含まれるものへ送る
    /// - Note: 宛先がもうつながっていなければ送らない。送信に失敗するとセッションを切ってエラーを投げる
    func send(_ data: Data, to peers: Set<CohabitantRegistrationPeerID>) throws
    /// 切断して、出来事のハンドラを手放す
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

    init(myPeerID: CohabitantRegistrationPeerID) {
        self.myPeerID = myPeerID
    }

    func startScan() {}

    func finishScan() {}

    func send(_: Data, to _: Set<CohabitantRegistrationPeerID>) throws {}

    func stop() {}

}
