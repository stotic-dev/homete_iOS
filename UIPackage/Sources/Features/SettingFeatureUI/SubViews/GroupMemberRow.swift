//
//  GroupMemberRow.swift
//  homete
//
//  Created by 佐藤汰一 on 2026/05/18.
//

import HometeModel
import HometeUI
import SwiftUI

/// グループのメンバー1人分の行
/// - Note: プロフィール画像は保存先から読み込むため、ロジックを持つ側（`SettingFeature`）が`profileIcon`で渡す
public struct GroupMemberRow<ProfileIconContent: View>: View {

    let member: CohabitantMember
    let profileIcon: (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent

    public init(
        member: CohabitantMember,
        @ViewBuilder profileIcon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent
    ) {
        self.member = member
        self.profileIcon = profileIcon
    }

    public var body: some View {
        HStack(spacing: .zero) {
            ProfileNameLabel(member: member, size: .large, icon: profileIcon)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, .space8)
    }

}

#if DEBUG
#Preview(traits: .sizeThatFitsLayout) {
    GroupMemberRow(member: .init(id: "user1", userName: "山田太郎"), profileIcon: ProfileIcon.preview)
}

#Preview("GroupMemberRow_画像登録済み", traits: .sizeThatFitsLayout) {
    GroupMemberRow(
        member: .init(id: "user1", userName: "山田太郎", profileImageStoragePath: "Account/user1/ProfileImages/a.jpg"),
        profileIcon: ProfileIcon.preview
    )
}
#endif
