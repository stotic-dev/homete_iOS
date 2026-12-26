//
//  MultipeerP2PSessionConnection.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import MultipeerConnectivity

/// MultipeerConnectivityで張るP2Pセッション（`P2PSessionClient`の実体）
///
/// 探している間は自分を広告しながら近くの端末を検索し、見つけた端末を招待する。相手からの招待はすべて受け入れる。
/// `MCSession`のデリゲートは別のスレッドで呼ばれるため、出来事をいったん`AsyncStream`に積み、メインアクターで届いた順にハンドラへ渡す
@MainActor
public final class MultipeerP2PSessionConnection: P2PSessionConnection {

    /// P2P登録で広告・検索するサービスの種類。相手のアプリと同じ値でないと見つからない
    public static let registrationServiceType = "register"

    public let myPeerID: CohabitantRegistrationPeerID

    private let session: MCSession
    private let sessionDelegate: P2PSessionDelegate
    private let scanner: P2PScannerController
    private var eventTask: Task<Void, Never>?

    /// - Parameters:
    ///   - userName: 相手の一覧に出す自分の名前
    ///   - userDefaults: 自分のピアIDを保存しておく先。名前が変わらなければ同じピアIDを使い回す
    ///   - onEvent: つながった・切れた・受け取ったの出来事を届ける先
    public init(
        userName: String,
        userDefaults: UserDefaults,
        onEvent: @escaping P2PSessionClient.EventHandler
    ) {
        let myPeerData = MyPeerData.make(
            archivedData: userDefaults.data(forKey: MyPeerData.archivedDataKey),
            displayName: userName
        )
        userDefaults.set(myPeerData.archivedData, forKey: MyPeerData.archivedDataKey)
        let session = MCSession(peer: myPeerData.id, securityIdentity: nil, encryptionPreference: .required)
        let sessionDelegate = P2PSessionDelegate()
        session.delegate = sessionDelegate
        self.session = session
        self.sessionDelegate = sessionDelegate
        scanner = P2PScannerController(
            session: session,
            myPeerID: myPeerData.id,
            serviceType: Self.registrationServiceType
        )
        myPeerID = CohabitantRegistrationPeerID(displayName: myPeerData.id.displayName)
        eventTask = Task { [eventStream = sessionDelegate.eventStream] in
            for await event in eventStream {
                onEvent(event)
            }
        }
    }

    public func startScan() {
        scanner.startScan()
    }

    public func finishScan() {
        scanner.finishScan()
    }

    /// 宛先は表示名で表されるため、接続中の`MCPeerID`から同じ名前のものを引き当てる
    /// - Note: 送信に失敗した接続は続行できないため切断し、画面へ伝えられるようエラーは投げ直す
    public func send(_ data: Data, to peers: Set<CohabitantRegistrationPeerID>) throws {
        let targets = session.connectedPeers.filter { peers.contains(.init(displayName: $0.displayName)) }
        // 相手が切断済みで宛先が残っていない場合は、接続の変化を検知する側で扱うため送信しない
        guard !targets.isEmpty else { return }
        do {
            try session.send(data, toPeers: targets, with: .reliable)
            print("sent data to: \(targets.map(\.displayName))")
        } catch {
            print("Failed send message to: \(targets.map(\.displayName)), error: \(error)")
            session.disconnect()
            throw error
        }
    }

    public func stop() {
        scanner.finishScan()
        session.disconnect()
        sessionDelegate.finish()
        eventTask?.cancel()
        eventTask = nil
    }

}
