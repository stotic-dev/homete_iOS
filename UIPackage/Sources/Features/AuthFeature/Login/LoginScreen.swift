//
//  LoginScreen.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/03.
//

import AuthFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// すでにアカウントを持っている人の、Apple IDでのログイン
///
/// 状態とログインは`LoginViewModel`が持ち、このViewはつなぐだけにする。説明画面（`WelcomeScreen`）がシートで出す。
struct LoginScreen: View {

    let viewModel: LoginViewModel

    var body: some View {
        LoginView {
            SignInUpWithAppleButton { result in
                viewModel.send(.signInWithAppleFinished(result))
            }
        }
        .fullScreenLoadingIndicator(isLoading: viewModel.state.isLoading)
        .commonError(content: errorContent)
        .trackScreenView(.login)
    }

}

// MARK: - プレゼンテーションロジック

private extension LoginScreen {

    var errorContent: Binding<DomainErrorAlertContent> {
        .init(
            get: { viewModel.state.error.map { .init(isPresenting: true, error: $0) } ?? .initial },
            set: { content in
                if !content.isPresenting {
                    viewModel.send(.errorDismissed)
                }
            }
        )
    }

}
