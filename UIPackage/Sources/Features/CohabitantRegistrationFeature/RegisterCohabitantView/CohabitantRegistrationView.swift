//
//  CohabitantRegistrationView.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/11.
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// 近くの相手とP2Pで同居人登録をする画面
///
/// アカウントの確認・セッション・招待リンクの共有・閉じることは`CohabitantRegistrationViewModel`が持ち（doc/adr/0072）、
/// このViewは環境から依存を集めてつなぐだけにする
public struct CohabitantRegistrationView: View {

    @Environment(\.loginContext.account) var account
    @Environment(AccountStore.self) var accountStore
    @Environment(SentInvitationStore.self) var sentInvitationStore
    @Environment(\.appDependencies) var appDependencies

    public init() {}

    public var body: some View {
        CohabitantRegistrationContent(
            viewModel: .init(
                account: account,
                dependencies: .init(
                    analyticsClient: appDependencies.analyticsClient,
                    cohabitantInvitationClient: appDependencies.cohabitantInvitationClient,
                    p2pSessionClient: appDependencies.p2pSessionClient,
                    isInvitationAvailable: CohabitantInvitationLink.isAvailable,
                    accountStore: accountStore,
                    sentInvitationStore: sentInvitationStore
                )
            )
        )
    }

}

/// ViewModelを作って持ち、登録の画面へつなぐ
///
/// - Note: ViewModelは画面を破棄したときに`@State`ごと手放す。セッションは画面が隠れたとき（`disappeared`）に止める
private struct CohabitantRegistrationContent: View {

    @Environment(\.dismiss) var dismiss
    @State var viewModel: CohabitantRegistrationViewModel

    init(viewModel: @autoclosure () -> CohabitantRegistrationViewModel) {
        _viewModel = State(wrappedValue: viewModel())
    }

    var body: some View {
        NavigationStack {
            ZStack {
                if viewModel.state.registration != nil {
                    CohabitantRegistrationSession(viewModel: viewModel)
                }
            }
            .fullScreenLoadingIndicator(isLoading: viewModel.state.isLoading)
            .inlineNavigationBarTitleDisplayMode()
            .leadingToolbarItem {
                NavigationBarButton(label: .close) {
                    viewModel.send(.closeTapped)
                }
            }
        }
        .commonError(content: errorContent)
        .alert(
            .localized("登録処理を終了しますか？"),
            isPresented: .init(
                get: { viewModel.state.isPresentingCancelConfirm },
                set: { isPresented in
                    guard !isPresented else { return }
                    viewModel.send(.cancelConfirmDismissed)
                }
            )
        ) {
            Button(role: .destructive) {
                viewModel.send(.cancelConfirmed)
            } label: {
                Text("終了する", bundle: #bundle)
            }
        } message: {
            Text("登録を終了すると、また初めから登録し直す必要があります。", bundle: #bundle)
        }
        .onAppear {
            viewModel.send(.appeared)
        }
        .onDisappear {
            viewModel.send(.disappeared)
        }
        .onChange(of: viewModel.state.isFinished) {
            guard viewModel.state.isFinished else { return }
            dismiss()
        }
        .trackScreenView(.cohabitantRegistration)
    }

    var errorContent: Binding<DomainErrorAlertContent> {
        .init(
            get: { .init(isPresenting: viewModel.state.error != nil, error: viewModel.state.error) },
            set: { newValue in
                guard !newValue.isPresenting else { return }
                viewModel.send(.errorDismissed)
            }
        )
    }

}
