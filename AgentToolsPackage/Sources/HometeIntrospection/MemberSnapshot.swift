//
//  MemberSnapshot.swift
//  AgentToolsPackage
//

import HometeDomain

/// 画面に名前とプロフィール画像を出すメンバー
public struct MemberSnapshot: Codable, Equatable, Sendable {

    public var userId: String
    public var userName: String
    /// プロフィール画像の保存先。画像を登録していなければ`nil`（画面は既定のアイコンを出す）
    public var profileImageStoragePath: String?

    public init(userId: String, userName: String, profileImageStoragePath: String? = nil) {
        self.userId = userId
        self.userName = userName
        self.profileImageStoragePath = profileImageStoragePath
    }

    init(_ member: CohabitantMember) {
        self.init(
            userId: member.id,
            userName: member.userName,
            profileImageStoragePath: member.profileImageStoragePath
        )
    }

}
