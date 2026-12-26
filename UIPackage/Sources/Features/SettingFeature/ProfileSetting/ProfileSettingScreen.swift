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
        // 保存している途中は、結果を伝えられるよう閉じさせない。変更があれば、閉じずに破棄の確認を出す
        .interactiveDismissDisabled(!viewModel.state.canDismissInteractively) {
            viewModel.send(.dismissAttempted)
        }
        .alert(
            .localized("変更を保存せずに閉じますか？"),
            isPresented: isPresentedDiscardConfirm
        ) {
            Button(.localized("破棄して閉じる"), role: .destructive) {
                viewModel.send(.discardConfirmed)
            }
            Button(.localized("編集を続ける"), role: .cancel) {}
        } message: {
            Text("保存していない変更は失われます。", bundle: #bundle)
        }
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
            isPreparingImage: viewModel.state.isPreparingImage,
            isSaving: viewModel.state.isSaving,
            canPickImage: viewModel.state.canPickImage,
            canSave: viewModel.state.canSave,
            canClose: viewModel.state.canClose,
            profileIcon: { diameter in
                if let pendingImage = viewModel.state.pendingImage {
                    PendingProfileImageComponent(image: pendingImage, diameter: diameter)
                } else {
                    ProfileImageLoader(
                        storagePath: accountStore.account?.profileImageStoragePath,
                        diameter: diameter
                    ) { image in
                        ProfileIcon(image: image, diameter: diameter)
                    }
                }
            },
            onTapChangeImage: { tappedChangeImageButton() },
            onTapClose: { viewModel.send(.closeTapped) },
            onTapSave: { viewModel.send(.saveTapped) }
        )
        .profileImagePicker(isPresented: $isShowImagePicker) { picked in
            viewModel.send(.imagePicked(picked))
        }
        .profileImageCropCover(viewModel)
        .profileSettingErrorAlert(viewModel)
    }

}

// MARK: - プレゼンテーションロジック

private extension ProfileSettingScreen {

    var isPresentedDiscardConfirm: Binding<Bool> {
        .init {
            viewModel.state.isPresentedDiscardConfirm
        } set: { isPresented in
            if !isPresented {
                viewModel.send(.discardConfirmDismissed)
            }
        }
    }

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
