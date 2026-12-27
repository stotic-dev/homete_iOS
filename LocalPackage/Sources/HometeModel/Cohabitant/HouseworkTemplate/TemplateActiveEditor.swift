//
//  TemplateActiveEditor.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/05/18.
//

public struct TemplateActiveEditor: Equatable, Sendable {

    public let id: String
    public let userName: String
    /// プロフィール画像の保存先。未登録なら`nil`
    public let profileImageStoragePath: String?

    public init(
        id: String,
        userName: String,
        profileImageStoragePath: String? = nil
    ) {
        self.id = id
        self.userName = userName
        self.profileImageStoragePath = profileImageStoragePath
    }

}
