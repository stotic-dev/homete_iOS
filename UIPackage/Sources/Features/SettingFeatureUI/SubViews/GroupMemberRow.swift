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
/// - Note: プロフィール画像は保存先から読み込むため、ロジックを持つ側（`SettingFeature`）が`icon`で渡す
public struct GroupMemberRow<Icon: View>: View {

    let member: CohabitantMember
    let icon: Icon

    public init(member: CohabitantMember, @ViewBuilder icon: () -> Icon) {
        self.member = member
        self.icon = icon()
    }

    public var body: some View {
        HStack(spacing: .space16) {
            icon
            Text(member.userName)
                .font(with: .body)
            Spacer()
        }
        .foregroundStyle(.textPrimary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, .space8)
    }

}

#Preview(traits: .sizeThatFitsLayout) {
    GroupMemberRow(member: .init(id: "user1", userName: "山田太郎")) {
        ProfileIcon(image: nil)
    }
}

#if DEBUG
#Preview("GroupMemberRow_画像登録済み", traits: .sizeThatFitsLayout) {
    GroupMemberRow(member: .init(id: "user1", userName: "山田太郎")) {
        ProfileIcon(image: .makeForPreview(width: 80, height: 80))
    }
}
#endif
