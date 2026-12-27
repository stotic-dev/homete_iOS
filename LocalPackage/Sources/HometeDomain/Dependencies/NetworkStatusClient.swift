//
//  NetworkStatusClient.swift
//  LocalPackage
//

import Foundation

/// 端末のネットワークの状態を返すClient
///
/// 実装は起動したときから経路の変化を監視し続け、最後に分かった状態を返す。呼ぶたびに調べに行かないので、
/// バックエンドの関数を呼ぶ前に毎回確かめてよい。
public struct NetworkStatusClient: Sendable {

    /// 通信できる経路があるか
    ///
    /// 監視を始めた直後で、まだ分からないときは`true`を返す。オフラインと言い切れるときだけ`false`にし、
    /// それ以外は呼んでみて、失敗したらそのエラーを出す。
    public let isOnline: @Sendable () -> Bool

    public init(isOnline: @Sendable @escaping () -> Bool = { true }) {
        self.isOnline = isOnline
    }

}

public extension NetworkStatusClient {

    static let previewValue = NetworkStatusClient()

}
