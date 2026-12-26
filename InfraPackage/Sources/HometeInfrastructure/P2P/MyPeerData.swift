//
//  MyPeerData.swift
//  InfraPackage
//
//  Created by 佐藤汰一 on 2025/08/30.
//

import HometeDomain
import MultipeerConnectivity

struct MyPeerData: Equatable {

    /// 自分のピアIDを保存しておくキー。以前は`@AppStorage`で同じキーに保存していたので、保存済みのピアIDをそのまま使える
    static let archivedDataKey = "archivedPeerIDDataKey"

    let id: MCPeerID
    let archivedData: Data?

    /// 自分の`MCPeerID`を用意する。保存しておいたものが今のユーザー名で作ったものなら使い回す
    /// - Note: `displayName`は`CohabitantRegistrationPeerID.make`で上限（UTF-8で63バイト）に収める。
    ///         超えると`MCPeerID`の初期化が例外で落ちるため（#591）
    static func make(archivedData: Data?, displayName: String) -> Self {
        if let archivedData,
           let archivedPeerID = try? NSKeyedUnarchiver.unarchivedObject(ofClass: MCPeerID.self, from: archivedData),
           CohabitantRegistrationPeerID(displayName: archivedPeerID.displayName).isMade(byUserName: displayName) {
            return .init(id: archivedPeerID, archivedData: archivedData)
        }

        let peerID = CohabitantRegistrationPeerID.make(userName: displayName, uniqueId: UUID().uuidString)
        let myPeerID = MCPeerID(displayName: peerID.displayName)
        let newArchivedData = try? NSKeyedArchiver.archivedData(withRootObject: myPeerID, requiringSecureCoding: true)
        return .init(id: myPeerID, archivedData: newArchivedData)
    }

}
