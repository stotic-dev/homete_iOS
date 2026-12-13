//
//  ProfileImageErrorAlert.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import SwiftUI

extension View {

    /// プロフィール画像を保存できなかったことを伝えるアラートを出す。閉じたらエラーを消す
    func profileImageErrorAlert(_ viewModel: ProfileImageViewModel) -> some View {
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

    func title(of error: ProfileImageError?) -> LocalizedStringResource {
        switch error {
        case .unreadable:
            .localized("写真を読み込めませんでした")

        case .saveFailed, nil:
            .localized("プロフィール画像を保存できませんでした")
        }
    }

    func message(of error: ProfileImageError?) -> LocalizedStringResource {
        switch error {
        case .unreadable:
            .localized("別の写真を選んでください。")

        case .saveFailed, nil:
            .localized("通信環境の良いところで、もう一度お試しください。前の画像はそのまま残っています。")
        }
    }

}
