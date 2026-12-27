//
//  ProfileNameLabel.swift
//  LocalPackage
//

import HometeModel
import HometeResources
import SwiftUI

/// グループのメンバーのプロフィール画像と名前のセット
///
/// メンバーの名前を出すところでは、どこでもこれを使う。画像の読み込みは持たず、保存先と直径から画像のViewを作る
/// `icon`をロジックを持つView（`XxxFeature`）から差し込んでもらう（`ProfileImageLoader`と`ProfileIcon`を組み合わせる）。
///
/// - 複数人のときは、画像を少しずつ重ねて並べ、名前を「・」でつなぐ
/// - 名前は1行に収め、収まらなければ末尾を省略する。画像は縮めない
/// - 画像が未登録の人の出し方は`icon`に任せる（`ProfileIcon`は既定のアイコンを出す）
public struct ProfileNameLabel<Icon: View>: View {

    let members: [CohabitantMember]
    let size: Size
    let showsHonorific: Bool
    let icon: (_ storagePath: String?, _ diameter: CGFloat) -> Icon

    /// - Parameters:
    ///   - members: 並べるメンバー。1人以上を渡す
    ///   - size: 並べる場所に合わせた大きさ
    ///   - showsHonorific: 名前に「さん」を付けるかどうか。名前だけを行に添えて「誰が」を示すときに付ける
    ///   - icon: プロフィール画像。保存先と直径から、読み込んで表示するViewを返す
    public init(
        members: [CohabitantMember],
        size: Size,
        showsHonorific: Bool = false,
        @ViewBuilder icon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> Icon
    ) {
        self.members = members
        self.size = size
        self.showsHonorific = showsHonorific
        self.icon = icon
    }

    /// 1人分の画像と名前
    public init(
        member: CohabitantMember,
        size: Size,
        showsHonorific: Bool = false,
        @ViewBuilder icon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> Icon
    ) {
        self.init(members: [member], size: size, showsHonorific: showsHonorific, icon: icon)
    }

    public var body: some View {
        HStack(spacing: size.spacing) {
            icons
                .accessibilityHidden(true)
            Text(verbatim: nameText)
                .font(with: size.font)
                .foregroundStyle(.textPrimary)
                .lineLimit(1)
        }
    }

}

public extension ProfileNameLabel {

    /// 並べる場所に合わせた大きさ。画像の直径と名前の文字の大きさを組みで決める
    enum Size: Sendable {

        /// 一覧の行に、小さな文字で添えるとき（家事の一覧の担当者など）
        case small
        /// カードの行に、本文の大きさで並べるとき（家事の詳細の担当者・担当者の選択など）
        case medium
        /// メンバーの一覧の行として並べるとき（設定のメンバー一覧など）
        case large

        /// 画像の直径
        public var diameter: CGFloat {
            switch self {
            case .small:
                20

            case .medium:
                28

            case .large:
                40
            }
        }

    }

}

// MARK: - UI定義

private extension ProfileNameLabel {

    var icons: some View {
        HStack(spacing: -size.overlap) {
            ForEach(members, id: \.id) { member in
                icon(member.profileImageStoragePath, size.diameter)
                    // 重ねたときに、後ろの画像との境目が見えるようにする
                    .overlay {
                        if members.count > 1 {
                            Circle()
                                .stroke(.backgroundCard, lineWidth: 1.5)
                        }
                    }
            }
        }
    }

    var nameText: String {
        members
            .map { member in
                guard showsHonorific else { return member.userName }
                return LocalizedStringResource
                    .localized("\(member.userName)さん", comment: "メンバーの名前に付ける敬称")
                    .resolved()
            }
            .joined(separator: LocalizedStringResource.localized("・", comment: "メンバーの名前を並べるときの区切り").resolved())
    }

}

private extension ProfileNameLabel.Size {

    var font: DesignSystem.Font {
        switch self {
        case .small:
            .boldCaption

        case .medium, .large:
            .body
        }
    }

    var spacing: CGFloat {
        switch self {
        case .small:
            .space4

        case .medium:
            .space8

        case .large:
            .space16
        }
    }

    /// 複数人のときに画像を重ねる幅
    var overlap: CGFloat {
        diameter * 0.3
    }

}

#if DEBUG
#Preview("ProfileNameLabel_大きさ", traits: .sizeThatFitsLayout) {
    VStack(alignment: .leading, spacing: .space16) {
        ProfileNameLabel(
            member: .init(id: "1", userName: "はなこ"),
            size: .small,
            showsHonorific: true,
            icon: ProfileIcon.preview
        )
        ProfileNameLabel(member: .init(id: "1", userName: "はなこ"), size: .medium, icon: ProfileIcon.preview)
        ProfileNameLabel(member: .init(id: "1", userName: "はなこ"), size: .large, icon: ProfileIcon.preview)
    }
    .padding(.space16)
}

#Preview("ProfileNameLabel_プロフィール画像あり", traits: .sizeThatFitsLayout) {
    VStack(alignment: .leading, spacing: .space16) {
        ProfileNameLabel(
            member: .init(id: "1", userName: "はなこ", profileImageStoragePath: "Account/1/ProfileImages/a.jpg"),
            size: .small,
            showsHonorific: true,
            icon: ProfileIcon.preview
        )
        ProfileNameLabel(
            member: .init(id: "1", userName: "はなこ", profileImageStoragePath: "Account/1/ProfileImages/a.jpg"),
            size: .medium,
            icon: ProfileIcon.preview
        )
        ProfileNameLabel(
            member: .init(id: "1", userName: "はなこ", profileImageStoragePath: "Account/1/ProfileImages/a.jpg"),
            size: .large,
            icon: ProfileIcon.preview
        )
    }
    .padding(.space16)
}

// 画像を登録している人としていない人が並ぶと、登録していない人だけ既定のアイコンになる
#Preview("ProfileNameLabel_複数人", traits: .sizeThatFitsLayout) {
    VStack(alignment: .leading, spacing: .space16) {
        ProfileNameLabel(
            members: [
                .init(id: "1", userName: "たろう", profileImageStoragePath: "Account/1/ProfileImages/a.jpg"),
                .init(id: "2", userName: "はなこ"),
            ],
            size: .small,
            showsHonorific: true,
            icon: ProfileIcon.preview
        )
        ProfileNameLabel(
            members: [
                .init(id: "1", userName: "たろう", profileImageStoragePath: "Account/1/ProfileImages/a.jpg"),
                .init(id: "2", userName: "はなこ"),
                .init(id: "3", userName: "じろう"),
            ],
            size: .medium,
            icon: ProfileIcon.preview
        )
    }
    .padding(.space16)
}

// 名前が収まらないときは、画像を縮めずに名前の末尾を省略する
#Preview("ProfileNameLabel_長い名前", traits: .sizeThatFitsLayout) {
    VStack(alignment: .leading, spacing: .space16) {
        ProfileNameLabel(
            member: .init(id: "1", userName: "じゅげむじゅげむごこうのすりきれかいじゃりすいぎょのすいぎょうまつ"),
            size: .medium,
            icon: ProfileIcon.preview
        )
        ProfileNameLabel(
            members: [
                .init(id: "1", userName: "じゅげむじゅげむごこうのすりきれ"),
                .init(id: "2", userName: "かいじゃりすいぎょのすいぎょうまつ"),
            ],
            size: .small,
            showsHonorific: true,
            icon: ProfileIcon.preview
        )
    }
    .frame(width: 280, alignment: .leading)
    .padding(.space16)
}
#endif
