//
//  HouseworkTemplateEditorsLabel.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/05/15.
//

import HometeModel
import HometeUI
import SwiftUI

public struct HouseworkTemplateEditorsLabel<ProfileIconContent: View>: View {

    @Binding var bannerDismissedInSession: Bool
    let activeEditors: [TemplateActiveEditor]
    /// 編集中の人のプロフィール画像。保存先から読み込むため、ロジックを持つ側（`HouseworkTemplateFeature`）が渡す
    let profileIcon: (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent

    public init(
        bannerDismissedInSession: Binding<Bool>,
        activeEditors: [TemplateActiveEditor],
        @ViewBuilder profileIcon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent
    ) {
        _bannerDismissedInSession = bannerDismissedInSession
        self.activeEditors = activeEditors
        self.profileIcon = profileIcon
    }

    public var body: some View {
        if activeEditors.isEmpty {
            EmptyView()
        } else {
            VStack(spacing: .space8) {
                HStack(spacing: .space8) {
                    // 「編集中: 〜」という文の中に名前があるので、ProfileNameLabelではなく画像だけを文の前に重ねて置く
                    ProfileIconStack(members: editorMembers, diameter: Self.editorIconDiameter, icon: profileIcon)
                    Text("編集中: \(activeEditors.map(\.userName).joined(separator: ", "))", bundle: #bundle)
                        .font(with: .caption)
                        .foregroundStyle(.textPrimary)
                    Spacer(minLength: .zero)
                }
                if !bannerDismissedInSession {
                    HouseworkTemplateConflictBanner {
                        withAnimation {
                            bannerDismissedInSession = true
                        }
                    }
                }
            }
        }
    }

}

private extension HouseworkTemplateEditorsLabel {

    var editorMembers: [CohabitantMember] {
        activeEditors.map {
            .init(id: $0.id, userName: $0.userName, profileImageStoragePath: $0.profileImageStoragePath)
        }
    }

    /// 編集中の人のプロフィール画像の直径。「編集中: 〜」の文字（`caption`）と並べて浮かない大きさ
    static var editorIconDiameter: CGFloat {
        20
    }

}

#if DEBUG
#Preview(traits: .sizeThatFitsLayout) {
    VStack(alignment: .leading) {
        HouseworkTemplateEditorsLabel(
            bannerDismissedInSession: .constant(false),
            activeEditors: [
                .init(id: "1", userName: "Aさん", profileImageStoragePath: "Account/1/ProfileImages/a.jpg"),
                .init(id: "2", userName: "Bさん"),
            ],
            profileIcon: ProfileIcon.preview
        )
        HouseworkTemplateEditorsLabel(
            bannerDismissedInSession: .constant(true),
            activeEditors: [
                .init(id: "1", userName: "Aさん"),
            ],
            profileIcon: ProfileIcon.preview
        )
        HouseworkTemplateEditorsLabel(
            bannerDismissedInSession: .constant(false),
            activeEditors: [],
            profileIcon: ProfileIcon.preview
        )
    }
    .padding()
}
#endif
