//
//  ProfileIconStack.swift
//  LocalPackage
//

import HometeModel
import HometeResources
import SwiftUI

/// グループのメンバーのプロフィール画像を、少しずつ重ねて横に並べる
///
/// 名前と並べるときは`ProfileNameLabel`を使う。名前が文の中に入るなど、`ProfileNameLabel`の並べ方で表せないところで、
/// 画像だけを並べるのに使う。画像の読み込みは持たず、`icon`をロジックを持つView（`XxxFeature`）から差し込んでもらう。
public struct ProfileIconStack<Icon: View>: View {

    let members: [CohabitantMember]
    let diameter: CGFloat
    let icon: (_ storagePath: String?, _ diameter: CGFloat) -> Icon

    /// - Parameters:
    ///   - members: 並べるメンバー
    ///   - diameter: 画像1つの直径
    ///   - icon: プロフィール画像。保存先と直径から、読み込んで表示するViewを返す
    public init(
        members: [CohabitantMember],
        diameter: CGFloat,
        @ViewBuilder icon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> Icon
    ) {
        self.members = members
        self.diameter = diameter
        self.icon = icon
    }

    public var body: some View {
        HStack(spacing: -diameter * 0.3) {
            ForEach(members, id: \.id) { member in
                icon(member.profileImageStoragePath, diameter)
                    // 重ねたときに、後ろの画像との境目が見えるようにする
                    .overlay {
                        if members.count > 1 {
                            Circle()
                                .stroke(.backgroundCard, lineWidth: 1.5)
                        }
                    }
            }
        }
        .accessibilityHidden(true)
    }

}

#if DEBUG
#Preview("ProfileIconStack_1人", traits: .sizeThatFitsLayout) {
    // 1人のときは縁を描かない
    HStack(spacing: .space16) {
        ProfileIconStack(
            members: [.init(id: "1", userName: "はなこ", profileImageStoragePath: "Account/1/ProfileImages/a.jpg")],
            diameter: 20,
            icon: ProfileIcon.preview
        )
        ProfileIconStack(members: [.init(id: "2", userName: "たろう")], diameter: 20, icon: ProfileIcon.preview)
    }
    .padding(.space16)
    .background(.backgroundCard)
}

#Preview("ProfileIconStack_複数人", traits: .sizeThatFitsLayout) {
    // 重ねたときはカードの色の縁で境目を見せる。画像を登録していない人だけ既定のアイコンになる
    VStack(alignment: .leading, spacing: .space16) {
        ProfileIconStack(
            members: [
                .init(id: "1", userName: "はなこ", profileImageStoragePath: "Account/1/ProfileImages/a.jpg"),
                .init(id: "2", userName: "たろう"),
            ],
            diameter: 20,
            icon: ProfileIcon.preview
        )
        ProfileIconStack(
            members: [
                .init(id: "1", userName: "はなこ", profileImageStoragePath: "Account/1/ProfileImages/a.jpg"),
                .init(id: "2", userName: "たろう", profileImageStoragePath: "Account/2/ProfileImages/b.jpg"),
                .init(id: "3", userName: "じろう"),
            ],
            diameter: 28,
            icon: ProfileIcon.preview
        )
        ProfileIconStack(
            members: [.init(id: "2", userName: "たろう"), .init(id: "3", userName: "じろう")],
            diameter: 20,
            icon: ProfileIcon.preview
        )
    }
    .padding(.space16)
    .background(.backgroundCard)
}
#endif
