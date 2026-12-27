//
//  HouseworkRequestSheet.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// 家事をお願いする人を選ぶハーフモーダル（ADR-0087）
///
/// 状態と操作は`HouseworkRequestViewModel`が持ち、出す側のViewModelがこのシートを出すかを決める。このViewはつなぐだけにする。
struct HouseworkRequestSheet: View {

    let viewModel: HouseworkRequestViewModel

    var body: some View {
        NavigationStack {
            HouseworkRequestView(
                selectableMembers: viewModel.selectableMembers,
                selectedMemberId: viewModel.state.selectedMemberId,
                itemCount: viewModel.items.count,
                isReassigning: viewModel.isReassigning,
                canRequest: viewModel.canRequest,
                profileIcon: { storagePath, diameter in
                    ProfileImageLoader(storagePath: storagePath, diameter: diameter) { image in
                        ProfileIcon(image: image, diameter: diameter)
                    }
                },
                onSelectMember: { viewModel.send(.memberSelected(userId: $0)) },
                onTapClose: { viewModel.send(.closeTapped) },
                onTapRequest: { viewModel.send(.requestTapped) }
            )
        }
        .presentationDragIndicator(.visible)
        // お願いの途中でシートだけ閉じると、結果を受け取れずに子のViewModelが残るため、下へのスワイプで閉じさせない
        .interactiveDismissDisabled(viewModel.state.isSaving)
        .fullScreenLoadingIndicator(LoadingStateStore(isLoading: viewModel.state.isSaving))
        .commonError(content: errorContent)
        .trackScreenView(.houseworkRequest)
    }

}

private extension HouseworkRequestSheet {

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
