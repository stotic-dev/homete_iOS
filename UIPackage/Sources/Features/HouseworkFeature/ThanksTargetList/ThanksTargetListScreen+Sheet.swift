//
//  ThanksTargetListScreen+Sheet.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// 今日・過去のありがとうの一覧で共通の、メッセージを添えるシート・演出・エラーの表示
extension View {

    func thanksTargetListSheet(_ viewModel: ThanksTargetListViewModel<some Any>) -> some View {
        sheet(
            item: .init(
                get: { viewModel.thanks },
                set: { newValue in
                    if newValue == nil {
                        viewModel.send(.thanksDismissed)
                    }
                }
            ),
            onDismiss: { viewModel.send(.thanksDisappeared) },
            content: { thanks in
                HouseworkThanksScreen(viewModel: thanks)
            }
        )
        .thanksFeedback(trigger: viewModel.state.thanksFeedbackCount)
        .commonError(content: .init(
            get: { viewModel.state.error.map { .init(isPresenting: true, error: $0) } ?? .initial },
            set: { content in
                if !content.isPresenting {
                    viewModel.send(.errorDismissed)
                }
            }
        ))
    }

}

extension ThanksTargetListViewModel {

    var isSelectingBinding: Binding<Bool> {
        .init(get: { self.state.isSelecting }, set: { self.send(.selectingChanged($0)) })
    }

    var selectedIDsBinding: Binding<Set<String>> {
        .init(get: { self.state.selectedIDs }, set: { self.send(.selectionChanged($0)) })
    }

}
