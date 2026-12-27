//
//  HouseworkRequest.swift
//  LocalPackage
//

import Foundation

/// 家事を同居人にお願いしていること（ADR-0087）
///
/// 家事の状態（`HouseworkState`）とは別の任意のフィールドとして持つ。完了・やらない・未完了に戻すをしても消さず、
/// 取り下げたときだけ消える。書くのはhomete_backendの関数だけで、アプリは読むだけにする。
public struct HouseworkRequest: Equatable, Sendable, Hashable, Codable {

    /// お願いされた人のユーザーID
    public let requesteeId: String
    /// 最後にお願いした（付け替えた）人のユーザーID
    public let requesterId: String
    /// 最後にお願いした（付け替えた）日時
    public let requestedAt: Date

    public init(requesteeId: String, requesterId: String, requestedAt: Date) {
        self.requesteeId = requesteeId
        self.requesterId = requesterId
        self.requestedAt = requestedAt
    }

}
