//
//  CohabitantMember.swift
//  homete
//
//  Created by 佐藤汰一 on 2026/01/04.
//

public struct CohabitantMember: Equatable, Hashable, Sendable {

    /// メンバーのユーザーID
    public let id: String
    /// メンバーのユーザー名
    public let userName: String
    /// メンバーのプロフィール画像の保存先。未登録なら`nil`
    public let profileImageStoragePath: String?

    public init(id: String, userName: String, profileImageStoragePath: String? = nil) {
        self.id = id
        self.userName = userName
        self.profileImageStoragePath = profileImageStoragePath
    }

}
