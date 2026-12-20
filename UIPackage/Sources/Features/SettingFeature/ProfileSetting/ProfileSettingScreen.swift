//
//  ProfileSettingScreen.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SettingFeatureUI
import SwiftUI

/// プロフィール設定のシート。設定画面のプロフィールの行から開く
///
/// 状態と判断は`ProfileSettingViewModel`にあり、ここでは状態を読んで`send(_:)`するだけにする
struct ProfileSettingScreen: View {

    @Environment(AccountStore.self) var accountStore
    @Environment(\.dismiss) var dismiss

    /// 呼び出し側がシートを出している間持っておくViewModel
    let viewModel: ProfileSettingViewModel
    @State var isShowImagePicker = false

    var body: some View {
        NavigationStack {
            content
        }
        // 保存している途中は、結果を伝えられるよう閉じさせない
        .interactiveDismissDisabled(!viewModel.state.canClose)
        .onChange(of: viewModel.state.isFinished) { _, isFinished in
            if isFinished {
                dismiss()
            }
        }
        .trackScreenView(.profileSetting)
    }

}

// MARK: - UI定義

private extension ProfileSettingScreen {

    var content: some View {
        ProfileSettingView(
            userName: userNameBinding,
            isSavingImage: viewModel.state.saving == .image,
            isSavingUserName: viewModel.state.saving == .userName,
            canPickImage: viewModel.state.canPickImage,
            canSaveUserName: viewModel.state.canSaveUserName,
            canClose: viewModel.state.canClose,
            profileIcon: { diameter in
                ProfileImageComponent(
                    storagePath: accountStore.account?.profileImageStoragePath,
                    diameter: diameter
                )
            },
            onTapChangeImage: { tappedChangeImageButton() },
            onTapClose: { viewModel.send(.closeTapped) },
            onTapSave: { viewModel.send(.saveTapped) }
        )
        .profileImagePicker(isPresented: $isShowImagePicker) { picked in
            viewModel.send(.imagePicked(picked))
        }
        .profileSettingErrorAlert(viewModel)
    }

}

// MARK: - プレゼンテーションロジック

private extension ProfileSettingScreen {

    var userNameBinding: Binding<UserName> {
        .init {
            viewModel.state.userName
        } set: { userName in
            viewModel.send(.userNameChanged(userName.value))
        }
    }

    func tappedChangeImageButton() {
        guard viewModel.state.canPickImage else { return }
        isShowImagePicker = true
    }

}
