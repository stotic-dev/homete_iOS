//
//  ProfileSettingView.swift
//  LocalPackage
//

import HometeModel
import HometeUI
import SwiftUI

/// プロフィール設定の画面。自分のプロフィール画像とユーザー名を変える
/// - Note: 設定画面からシートで開く。画像は写真を選んだその場で、ユーザー名は右上の✓で保存する。保存の処理は`ProfileSettingScreen`が受け持つ
public struct ProfileSettingView<ProfileIconContent: View>: View {

    @Binding var userName: UserName
    /// プロフィール画像を保存している途中か
    let isSavingImage: Bool
    /// ユーザー名を保存している途中か
    let isSavingUserName: Bool
    let canPickImage: Bool
    let canSaveUserName: Bool
    let canClose: Bool
    /// 自分のプロフィール画像。保存先からの読み込みはロジックを持つ側（`SettingFeature`）が行う
    let profileIcon: (_ diameter: CGFloat) -> ProfileIconContent
    let onTapChangeImage: () -> Void
    let onTapClose: () -> Void
    let onTapSave: () -> Void

    public init(
        userName: Binding<UserName>,
        isSavingImage: Bool,
        isSavingUserName: Bool,
        canPickImage: Bool,
        canSaveUserName: Bool,
        canClose: Bool,
        @ViewBuilder profileIcon: @escaping (_ diameter: CGFloat) -> ProfileIconContent,
        onTapChangeImage: @escaping () -> Void,
        onTapClose: @escaping () -> Void,
        onTapSave: @escaping () -> Void
    ) {
        _userName = userName
        self.isSavingImage = isSavingImage
        self.isSavingUserName = isSavingUserName
        self.canPickImage = canPickImage
        self.canSaveUserName = canSaveUserName
        self.canClose = canClose
        self.profileIcon = profileIcon
        self.onTapChangeImage = onTapChangeImage
        self.onTapClose = onTapClose
        self.onTapSave = onTapSave
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: .space32) {
                profileImageSection
                userNameSection
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, .space16)
            .padding(.vertical, .space24)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(.localized("プロフィール設定"))
        .background(.backgroundScreen)
        .inlineNavigationBarTitleDisplayMode()
        .softTopScrollEdgeEffect()
        .leadingToolbarItem {
            NavigationBarButton(label: .close) {
                onTapClose()
            }
            .disabled(!canClose)
        }
        .trailingToolbarItem {
            saveButton
        }
    }

}

// MARK: - UI定義

private extension ProfileSettingView {

    /// 自分のプロフィール画像の直径
    static var iconDiameter: CGFloat {
        96
    }

    /// 自分のプロフィール画像と、変更するボタン
    var profileImageSection: some View {
        VStack(spacing: .space8) {
            profileIcon(Self.iconDiameter)
                .overlay {
                    // 読み込み中の回転はVRTが撮るたびに変わるため、保存中のPreviewは置いていない
                    if isSavingImage {
                        ProgressView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(.black.opacity(0.3), in: Circle())
                    }
                }
                .accessibilityLabel(.localized("プロフィール画像"))
            Button {
                onTapChangeImage()
            } label: {
                if isSavingImage {
                    Text("保存しています…", bundle: #bundle)
                } else {
                    Text("プロフィール画像を変更", bundle: #bundle)
                }
            }
            .font(with: .body)
            // 保存している途中に別の写真を選ぶと、どちらが残るか分からなくなるので選ばせない
            .disabled(!canPickImage)
        }
    }

    var userNameSection: some View {
        VStack(alignment: .leading, spacing: .space8) {
            Text("ユーザー名", bundle: #bundle)
                .font(with: .boldCaption)
                .foregroundStyle(.textSecondary)
                .padding(.horizontal, .space16)
                .accessibilityAddTraits(.isHeader)
            UserNameInputTextField(userName: $userName)
        }
    }

    @ViewBuilder
    var saveButton: some View {
        if isSavingUserName {
            ProgressView()
        } else {
            NavigationBarPrimaryActionButton(systemImage: "checkmark") {
                onTapSave()
            }
            .foregroundStyle(.textOnAccent)
            .disabled(!canSaveUserName)
            .accessibilityLabel(.localized("保存"))
        }
    }

}

#if DEBUG
#Preview("ProfileSettingView_画像未登録") {
    NavigationStack {
        ProfileSettingView(
            userName: .constant(.init(value: "たいち")),
            isSavingImage: false,
            isSavingUserName: false,
            canPickImage: true,
            canSaveUserName: false,
            canClose: true,
            profileIcon: { diameter in ProfileIcon(image: nil, diameter: diameter) },
            onTapChangeImage: {},
            onTapClose: {},
            onTapSave: {}
        )
    }
}

#Preview("ProfileSettingView_画像登録済み_名前を変更") {
    NavigationStack {
        ProfileSettingView(
            userName: .constant(.init(value: "はなこ")),
            isSavingImage: false,
            isSavingUserName: false,
            canPickImage: true,
            canSaveUserName: true,
            canClose: true,
            profileIcon: { diameter in
                ProfileIcon(image: .makeForPreview(width: 200, height: 200), diameter: diameter)
            },
            onTapChangeImage: {},
            onTapClose: {},
            onTapSave: {}
        )
    }
}

#Preview("ProfileSettingView_名前が長すぎる") {
    NavigationStack {
        ProfileSettingView(
            userName: .constant(.init(value: "あいうえおかきくけこさ")),
            isSavingImage: false,
            isSavingUserName: false,
            canPickImage: true,
            canSaveUserName: false,
            canClose: true,
            profileIcon: { diameter in ProfileIcon(image: nil, diameter: diameter) },
            onTapChangeImage: {},
            onTapClose: {},
            onTapSave: {}
        )
    }
}
#endif
