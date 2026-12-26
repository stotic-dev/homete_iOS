//
//  InquiryCreationScreen.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SettingFeatureUI
import SwiftUI

/// 問い合わせを作るシート
struct InquiryCreationScreen: View {

    let viewModel: InquiryCreationViewModel

    var body: some View {
        NavigationStack {
            InquiryCreationView(
                category: category,
                bodyText: bodyText,
                bodyValidation: viewModel.state.submission.bodyValidation,
                canSubmit: viewModel.canSubmit,
                isSending: viewModel.state.submission.isSending,
                onTapClose: { viewModel.send(.closeTapped) },
                onTapSubmit: { viewModel.send(.submitTapped) }
            )
        }
        // 入力の途中でシートを下げて、書いた内容を失わないようにする
        .interactiveDismissDisabled(viewModel.isDismissDisabled)
        .confirmationDialog(
            Text("入力した内容を破棄しますか？", bundle: #bundle),
            isPresented: isPresentedDiscardConfirm,
            titleVisibility: .visible
        ) {
            Button(.localized("破棄する"), role: .destructive) {
                viewModel.send(.discardConfirmed)
            }
        }
        .alert(
            Text("送信できませんでした", bundle: #bundle),
            isPresented: isPresentedFailure,
            presenting: viewModel.state.submission.failure
        ) { _ in
            Button(.localized("OK")) {}
        } message: { failure in
            Text(InquiryDisplayText.submitFailureMessage(failure, context: .creation))
        }
        .trackScreenView(.inquiryCreation)
    }

}

private extension InquiryCreationScreen {

    var category: Binding<InquiryCategory?> {
        Binding {
            viewModel.state.category
        } set: { category in
            viewModel.send(.categorySelected(category))
        }
    }

    var bodyText: Binding<String> {
        Binding {
            viewModel.state.submission.body
        } set: { body in
            viewModel.send(.bodyChanged(body))
        }
    }

    var isPresentedDiscardConfirm: Binding<Bool> {
        Binding {
            viewModel.state.isPresentedDiscardConfirm
        } set: { isPresented in
            if !isPresented {
                viewModel.send(.discardConfirmDismissed)
            }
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
