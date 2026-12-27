//
//  HouseworkRequest.swift
//  LocalPackage
//

import Foundation

/// 家事を同居人にお願いしていること（ADR-0087）
///
/// 家事の状態（`HouseworkState`）とは別の任意のフィールドとして持つ。完了・やらない・未完了に戻すをしても消さず、
/// 取り下げたときだけ消える。お願い・お願いし直し・取り下げはhomete_backendの関数で行い、アプリは読むだけにする。
public struct HouseworkRequest: Equatable, Sendable, Hashable, Codable {

    /// お願いされた人のユーザーID
    public let requesteeId: String
    /// 最後にお願いした（付け替えた）人のユーザーID
    public let requesterId: String
    /// 最初にお願いした人のユーザーID。付け替えても変わらない
    public let originalRequesterId: String
    /// 最後にお願いした（付け替えた）日時
    public let requestedAt: Date

    /// - Parameter originalRequesterId: 最初にお願いした人。省略すると`requesterId`（付け替えていないお願い）
    public init(requesteeId: String, requesterId: String, requestedAt: Date, originalRequesterId: String? = nil) {
        self.requesteeId = requesteeId
        self.requesterId = requesterId
        self.originalRequesterId = originalRequesterId ?? requesterId
        self.requestedAt = requestedAt
    }

    /// - Note: `originalRequesterId`が無い記録は、付け替えていないお願いとして読む。読めずに家事ごと捨てないため
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let requesterId = try container.decode(String.self, forKey: .requesterId)
        try self.init(
            requesteeId: container.decode(String.self, forKey: .requesteeId),
            requesterId: requesterId,
            requestedAt: container.decode(Date.self, forKey: .requestedAt),
            originalRequesterId: container.decodeIfPresent(String.self, forKey: .originalRequesterId)
        )
    }

    /// お願いした人（最後に付け替えた人か、最初にお願いした人）か
    public func isRequested(by userId: String) -> Bool {
        requesterId == userId || originalRequesterId == userId
    }

}
