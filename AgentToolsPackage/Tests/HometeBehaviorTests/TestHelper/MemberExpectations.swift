//
//  MemberExpectations.swift
//  AgentToolsPackage
//

import HometeIntrospection

/// シナリオのグループのメンバーが、画面に出るときの名前とプロフィール画像
extension MemberSnapshot {

    /// 自分（プロフィール画像を登録していない）
    static let own = MemberSnapshot(userId: "own", userName: "たいち")
    /// パートナー（プロフィール画像を登録している）
    static let partner = MemberSnapshot(
        userId: "partner",
        userName: "はなこ",
        profileImageStoragePath: "Account/partner/ProfileImages/partner.jpg"
    )

}
