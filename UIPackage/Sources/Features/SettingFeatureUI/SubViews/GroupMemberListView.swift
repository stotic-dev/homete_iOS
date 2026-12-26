//
//  GroupMemberListView.swift
//  homete
//
//  Created by 佐藤汰一 on 2026/05/18.
//

import HometeModel
import HometeUI
import SwiftUI

public struct GroupMemberListView<Icon: View>: View {

    let members: [CohabitantMember]
    /// メンバーのプロフィール画像。保存先から読み込むため、ロジックを持つ側（`SettingFeature`）が渡す
    let icon: (CohabitantMember) -> Icon

    public init(
        members: [CohabitantMember],
        @ViewBuilder icon: @escaping (CohabitantMember) -> Icon
    ) {
        self.members = members
        self.icon = icon
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: .space8) {
            sectionHeader
            sectionContent
        }
    }

}

// MARK: - UI定義

private extension GroupMemberListView {

    var sectionHeader: some View {
        HStack(spacing: .space8) {
            Image(systemName: "person.2.fill")
                .foregroundStyle(.textPrimary)
            Text("グループメンバー", bundle: #bundle)
                .font(with: .headLineS)
                .foregroundStyle(.textPrimary)
            Spacer()
        }
    }

    @ViewBuilder
    var sectionContent: some View {
        if members.isEmpty {
            emptyContent
        } else {
            membersContent
        }
    }

    var membersContent: some View {
        VStack(spacing: .zero) {
            ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                GroupMemberRow(member: member) {
                    icon(member)
                }
                if index < members.count - 1 {
                    Divider()
                        .padding(.leading, .space16)
                }
            }
        }
        .padding(.horizontal, .space16)
        .padding(.vertical, .space8)
        .background(.backgroundCard)
        .cornerRadius(.radius20)
    }

    var emptyContent: some View {
        Text("一緒に家事をするメンバーはまだいません", bundle: #bundle)
            .font(with: .body)
            .foregroundStyle(.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, .space16)
            .padding(.vertical, .space24)
            .background(.backgroundCard)
            .cornerRadius(.radius20)
    }

}

// MARK: - Preview定義

#Preview("GroupMemberListView_複数件", traits: .sizeThatFitsLayout) {
    GroupMemberListView(members: [
        .init(id: "user1", userName: "山田太郎"),
        .init(id: "user2", userName: "佐藤花子"),
        .init(id: "user3", userName: "田中次郎"),
    ]) { _ in
        ProfileIcon(image: nil)
    }
    .padding(.space16)
}

#Preview("GroupMemberListView_1件", traits: .sizeThatFitsLayout) {
    GroupMemberListView(members: [
        .init(id: "user1", userName: "山田太郎"),
    ]) { _ in
        ProfileIcon(image: nil)
    }
    .padding(.space16)
}

#Preview("GroupMemberListView_0件", traits: .sizeThatFitsLayout) {
    GroupMemberListView(members: []) { _ in
        ProfileIcon(image: nil)
    }
    .padding(.space16)
}
