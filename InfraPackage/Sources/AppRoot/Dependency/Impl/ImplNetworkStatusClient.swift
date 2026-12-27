//
//  ImplNetworkStatusClient.swift
//

import HometeDomain
import Network
import os

public extension NetworkStatusClient {

    /// `AppDependencies.liveValue`を組み立てる起動時から、経路の監視を始める
    static let liveValue: NetworkStatusClient = {
        let monitor = NetworkPathMonitor()
        return .init(isOnline: { monitor.isOnline })
    }()

}

/// `NWPathMonitor`で経路の変化を監視し続け、最後に分かった状態を持つ
private final class NetworkPathMonitor: Sendable {

    private let monitor = NWPathMonitor()
    /// 最初の経路が届くまでは、オフラインと言い切れないので`true`にしておく
    private let latestIsOnline = OSAllocatedUnfairLock(initialState: true)

    init() {
        monitor.pathUpdateHandler = { [latestIsOnline] path in
            // `requiresConnection`（VPNのオンデマンド接続など）は呼べば繋がることがあるので、オフラインにしない
            latestIsOnline.withLock { $0 = path.status != .unsatisfied }
        }
        monitor.start(queue: DispatchQueue(label: "NetworkPathMonitor"))
    }

    var isOnline: Bool {
        latestIsOnline.withLock { $0 }
    }

}
