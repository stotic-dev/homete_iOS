//
//  InquiryDetailScreen.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SettingFeatureUI
import SwiftUI

/// 問い合わせの詳細画面（メッセージ履歴と追加の送信）
///
/// 運営の返信を表示したら既読にし、送信・既読の結果は一覧の`InquiryListStore`にも反映する。
struct InquiryDetailScreen: View {

    @Environment(\.appDependencies.inquiryClient) var inquiryClient
    @Environment(\.appDependencies.networkStatusClient) var networkStatusClient
    @Environment(InquiryListStore.self) var inquiryListStore
    let inquiryId: String

    var body: some View {
        InquiryDetailContentScreen(viewModel: InquiryDetailViewModel(
            store: InquiryDetailStore(
                inquiryId: inquiryId,
                inquiryClient: inquiryClient,
                networkStatusClient: networkStatusClient,
                onUpdate: { [inquiryListStore] inquiry in
                    inquiryListStore.apply(inquiry)
                }
            ),
            tasks: TaskTracker()
        ))
    }

}

/// ViewModelを持ち、問い合わせの詳細を描く
private struct InquiryDetailContentScreen: View {

    @Environment(\.scenePhase) var scenePhase
    @State var viewModel: InquiryDetailViewModel

    var body: some View {
        InquiryDetailView(
            state: viewModel.state.detail,
            messageText: messageText,
            bodyValidation: viewModel.state.submission.bodyValidation,
            canSubmit: viewModel.state.submission.canSubmit,
            isSending: viewModel.state.submission.isSending,
            onTapLoadOlder: { viewModel.send(.loadOlderTapped) },
            onTapSubmit: { viewModel.send(.submitTapped) },
            onRefresh: { await viewModel.pullToRefresh() },
            onTapRetry: { viewModel.send(.retryTapped) }
        )
        .onAppear {
            viewModel.send(.appeared)
        }
        .onChange(of: scenePhase) { _, newPhase in
            // 開いている間に届いた返信を、アプリに戻ったときに表示して既読にする
            guard newPhase == .active else { return }
            viewModel.send(.becameActive)
        }
        .alert(
            Text("送信できませんでした", bundle: #bundle),
            isPresented: isPresentedFailure,
            presenting: viewModel.state.submission.failure
        ) { _ in
            Button(.localized("OK")) {}
        } message: { failure in
            Text(InquiryDisplayText.submitFailureMessage(failure, context: .message))
        }
        .trackScreenView(.inquiryDetail)
    }

}

private extension InquiryDetailContentScreen {

    var messageText: Binding<String> {
        Binding {
            viewModel.state.submission.body
        } set: { body in
            viewModel.send(.messageChanged(body))
        }
    }

    var isPresentedFailure: Binding<Bool> {
        Binding {
            viewModel.state.submission.failure != nil
        } set: { isPresented in
            if !isPresented {
                viewModel.send(.failureDismissed)
            }
        }
    }

}
