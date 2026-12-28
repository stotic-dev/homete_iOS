//
//  WelcomeScreen.swift
//  LocalPackage
//

import AuthFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// ログイン前にアプリを紹介し、匿名で始めるかApple IDでログインするかを選んでもらう画面
///
/// 状態と匿名サインイン・招待の読み込みは`WelcomeViewModel`が持ち、このViewはつなぐだけにする。見た目は`WelcomeView`が描く。
/// 招待リンクを開いてから起動した人には、誰から招待が届いているかを1枚目に出す。
public struct WelcomeScreen: View {

    @Environment(AccountAuthStore.self) var accountAuthStore
    @Environment(\.appDependencies.cohabitantInvitationClient) var cohabitantInvitationClient

    /// サインインの後にアカウントを取得できなかったときのエラー。受け取ったら`onReceiveAccountLoadFailure`で伝える
    let accountLoadFailure: DomainError?
    /// `accountLoadFailure`を表示に反映したことを伝える
    let onReceiveAccountLoadFailure: () -> Void

    public init(
        accountLoadFailure: DomainError? = nil,
        onReceiveAccountLoadFailure: @escaping () -> Void = {}
    ) {
        self.accountLoadFailure = accountLoadFailure
        self.onReceiveAccountLoadFailure = onReceiveAccountLoadFailure
    }

    public var body: some View {
        WelcomeContent(
            viewModel: .init(
                accountAuthStore: accountAuthStore,
                cohabitantInvitationClient: cohabitantInvitationClient
            ),
            accountLoadFailure: accountLoadFailure,
            onReceiveAccountLoadFailure: onReceiveAccountLoadFailure
        )
    }

}

/// ViewModelを作って持ち、`WelcomeView`へつなぐ
///
/// - Note: `onDisappear`でViewModelを閉じない。横向きのiPhoneではログインのシートが全画面になり、説明画面の`onDisappear`が
///         呼ばれるため、閉じると戻ってきても操作を受け付けなくなる。ViewModelは画面を破棄したときに`@State`ごと手放す
private struct WelcomeContent: View {

    @Environment(PendingInvitationStore.self) var pendingInvitationStore

    @State var viewModel: WelcomeViewModel
    @State var selectedPage: WelcomePage = .greeting

    let accountLoadFailure: DomainError?
    let onReceiveAccountLoadFailure: () -> Void

    init(
        viewModel: @autoclosure () -> WelcomeViewModel,
        accountLoadFailure: DomainError?,
        onReceiveAccountLoadFailure: @escaping () -> Void
    ) {
        _viewModel = State(wrappedValue: viewModel())
        self.accountLoadFailure = accountLoadFailure
        self.onReceiveAccountLoadFailure = onReceiveAccountLoadFailure
    }

    var body: some View {
        WelcomeView(
            selectedPage: $selectedPage,
            invitation: viewModel.state.invitation,
            onTapStart: {
                viewModel.send(.startTapped)
            },
            onTapExistingAccount: {
                viewModel.send(.existingAccountTapped)
            }
        )
        .trackScreenView(.welcome)
        // ログインは説明画面の続きではなく別の入口なので、説明画面の上にシートで重ね、下へスワイプして戻れるようにする
        .sheet(isPresented: isPresentedLogin) {
            if let login = viewModel.login {
                LoginScreen(viewModel: login)
            }
        }
        // ログイン前でも招待リンクは開けるため、表示中に開かれたら読み込み直す
        .task(id: pendingInvitationStore.pendingToken) {
            viewModel.send(.invitationTokenChanged(pendingInvitationStore.pendingToken))
        }
        .fullScreenLoadingIndicator(isLoading: viewModel.state.isLoading)
        .commonError(content: errorContent)
        // 起動時にアカウントを取得できず説明画面になった場合も、理由が分かるよう表示時点の値を拾う
        .onChange(of: accountLoadFailure, initial: true) {
            onChangeAccountLoadFailure()
        }
    }

}

// MARK: - プレゼンテーションロジック

private extension WelcomeContent {

    var isPresentedLogin: Binding<Bool> {
        .init(
            get: { viewModel.login != nil },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.loginDismissed)
                }
            }
        )
    }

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

    /// サインインの後にアカウントを取得できなかったら、ViewModelに伝えてから受け取ったことを返す
    func onChangeAccountLoadFailure() {
        guard let accountLoadFailure else { return }
        viewModel.send(.accountLoadFailed(accountLoadFailure))
        onReceiveAccountLoadFailure()
    }

}
