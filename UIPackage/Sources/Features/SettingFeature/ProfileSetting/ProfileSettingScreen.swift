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

/// プロフィール設定の画面。設定画面のプロフィールの行から開く
struct ProfileSettingScreen: View {

    @Environment(AccountStore.self) var accountStore

    /// 最初に作ったものを使い続け、画面が作り直されても入力中の名前・保存中の状態を失わない
    @State var viewModel: ProfileSettingViewModel
    @State var isShowImagePicker = false

    init(viewModel: ProfileSettingViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        ProfileSettingView(
            userName: userNameBinding,
            isSavingImage: viewModel.state.saving == .image,
            isSavingUserName: viewModel.state.saving == .userName,
            canPickImage: viewModel.state.canPickImage,
            canSaveUserName: viewModel.state.canSaveUserName,
            profileIcon: { diameter in
                ProfileImageComponent(
                    storagePath: accountStore.account?.profileImageStoragePath,
                    diameter: diameter
                )
            },
            onTapChangeImage: { tappedChangeImageButton() },
            onTapSave: { viewModel.send(.saveUserNameTapped) }
        )
        .profileImagePicker(isPresented: $isShowImagePicker) { picked in
            viewModel.send(.imagePicked(picked))
        }
        .profileSettingErrorAlert(viewModel)
        .trackScreenView(.profileSetting)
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
