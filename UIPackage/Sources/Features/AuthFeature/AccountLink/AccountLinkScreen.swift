//
//  AccountLinkScreen.swift
//  LocalPackage
//

import AuthFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// 匿名のアカウントをAppleアカウントと連携する画面
///
/// オンボーディング・全画面（匿名のままグループに参加している）・やることリスト・設定・Paywallの前で共通に使う。
/// 状態と連携・既存のアカウントへの切り替えは`AccountLinkViewModel`が持ち、このViewはつなぐだけにする。
public struct AccountLinkScreen: View {

    @Environment(AccountAuthStore.self) var accountAuthStore
    @Environment(\.appDependencies.analyticsClient) var analyticsClient

    let entry: AccountLinkEntry
    let onClose: (() -> Void)?
    let onCompleted: () -> Void

    /// - Parameters:
    ///   - entry: 連携を求めた場所
    ///   - onClose: 連携せずに閉じたとき。`nil`なら閉じるボタンを出さない（連携を必須にする）
    ///   - onCompleted: 連携した、または既存のアカウントへ切り替えたとき
    public init(
        entry: AccountLinkEntry,
        onClose: (() -> Void)? = nil,
        onCompleted: @escaping () -> Void = {}
    ) {
        self.entry = entry
        self.onClose = onClose
        self.onCompleted = onCompleted
    }

    public var body: some View {
        AccountLinkContent(viewModel: makeViewModel())
    }

    private func makeViewModel() -> AccountLinkViewModel {
        var onFinishWithoutLink: (@MainActor () -> Void)?
        if let onClose {
            onFinishWithoutLink = { onClose() }
        }
        return AccountLinkViewModel(
            entry: entry,
            accountAuthStore: accountAuthStore,
            analyticsClient: analyticsClient,
            onClose: onFinishWithoutLink,
            onCompleted: { [onCompleted] in onCompleted() }
        )
    }

}

/// ViewModelを作って持ち、`AccountLinkView`へつなぐ
///
/// - Note: `onDisappear`でViewModelを閉じない。上に別の画面が全画面で重なっただけでも呼ばれ、戻ってきても操作を受け付けなくなるため。
///         ViewModelは画面を破棄したときに`@State`ごと手放す
private struct AccountLinkContent: View {

    @State var viewModel: AccountLinkViewModel

    init(viewModel: @autoclosure () -> AccountLinkViewModel) {
        _viewModel = State(wrappedValue: viewModel())
    }

    var body: some View {
        NavigationStack {
            AccountLinkView(
                isBeforePurchase: viewModel.entry == .paywall,
                isClosable: viewModel.isClosable,
                onTapClose: {
                    viewModel.send(.closeTapped)
                },
                signInButton: {
                    SignInUpWithAppleButton { result in
                        viewModel.send(.signInWithAppleFinished(result))
                    }
                }
            )
        }
        .alert(
            .localized("このAppleアカウントは、すでに\(Constants.appName)で使われています"),
            isPresented: isPresentedExistingAccountAlert
        ) {
            Button(.localized("ログインする"), role: .destructive) {
                viewModel.send(.switchToExistingAccountTapped)
            }
            Button(.localized("キャンセル"), role: .cancel) {
                viewModel.send(.cancelSwitchingTapped)
            }
        } message: {
            Text(
                "そのアカウントでログインしますか？ここまでに登録したニックネームとパートナーは引き継がれず、削除されます。",
                bundle: #bundle
            )
        }
        .fullScreenLoadingIndicator(isLoading: viewModel.state.isLoading)
        .commonError(content: errorContent)
        .trackScreenView(.accountLink)
    }

}

// MARK: - プレゼンテーションロジック

private extension AccountLinkContent {

    var isPresentedExistingAccountAlert: Binding<Bool> {
        .init(
            get: { viewModel.state.isPresentingExistingAccountAlert },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.existingAccountAlertDismissed)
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

}
