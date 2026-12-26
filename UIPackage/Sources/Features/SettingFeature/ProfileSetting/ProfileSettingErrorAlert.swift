//
//  ProfileSettingErrorAlert.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import SwiftUI

extension View {

    /// プロフィールを保存できなかったことを伝えるアラートを出す。閉じたらエラーを消す
    func profileSettingErrorAlert(_ viewModel: ProfileSettingViewModel) -> some View {
        alert(
            title(of: viewModel.state.error),
            isPresented: .init {
                viewModel.state.error != nil
            } set: { isPresented in
                if !isPresented {
                    viewModel.send(.errorDismissed)
                }
            },
            actions: {},
            message: { Text(message(of: viewModel.state.error)) }
        )
    }

}

private extension View {

    func title(of error: ProfileSettingError?) -> LocalizedStringResource {
        switch error {
        case .imageUnreadable:
            .localized("写真を読み込めませんでした")

        case .imageSaveFailed, nil:
            .localized("プロフィール画像を保存できませんでした")

        case .userNameSaveFailed:
            .localized("ユーザー名を保存できませんでした")
        }
    }

    func message(of error: ProfileSettingError?) -> LocalizedStringResource {
        switch error {
        case .imageUnreadable:
            .localized("別の写真を選んでください。")

        case .imageSaveFailed, nil:
            .localized("通信環境の良いところで、もう一度お試しください。前の画像はそのまま残っています。")

        case .userNameSaveFailed:
            .localized("通信環境の良いところで、もう一度お試しください。")
        }
    }

}
