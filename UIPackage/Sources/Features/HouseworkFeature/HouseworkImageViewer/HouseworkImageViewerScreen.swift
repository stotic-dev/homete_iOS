//
//  HouseworkImageViewerScreen.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// 家事に添えた画像の拡大表示（消すときの確認と保存を受け持つ）
///
/// 状態と操作は`HouseworkImageViewerViewModel`が持ち、このViewはつなぐだけにする。
struct HouseworkImageViewerScreen: View {

    let viewModel: HouseworkImageViewerViewModel

    var body: some View {
        NavigationStack {
            HouseworkImageViewerView(
                images: viewModel.images,
                selectedId: .init(
                    get: { viewModel.state.selectedId },
                    set: { viewModel.send(.pageChanged($0)) }
                ),
                deletableIds: viewModel.deletableIds,
                onTapClose: { viewModel.send(.closeTapped) },
                onTapDelete: { image in viewModel.send(.deleteTapped(image.id)) },
                page: { image in
                    HouseworkImageComponent(
                        source: .stored(image),
                        maxPixelSize: HouseworkImageProcessor.maxPixelSize,
                        contentMode: .fit
                    )
                }
            )
            .disabled(viewModel.state.isDeleting)
        }
        .confirmationDialog(
            .localized("この画像を消しますか？"),
            isPresented: .init(
                get: { viewModel.state.deletingImage != nil },
                set: { isPresented in
                    if !isPresented {
                        viewModel.send(.deleteConfirmationDismissed)
                    }
                }
            ),
            titleVisibility: .visible,
            presenting: viewModel.state.deletingImage
        ) { image in
            Button(.localized("消す"), role: .destructive) {
                viewModel.send(.deleteConfirmed(image))
            }
            Button(.localized("キャンセル"), role: .cancel) {}
        } message: { _ in
            Text("同居人の画面からも見えなくなります。", bundle: #bundle)
        }
        .houseworkImageErrorAlert(imageError)
        .commonError(content: errorContent)
        .fullScreenLoadingIndicator(LoadingStateStore(isLoading: viewModel.state.isDeleting))
        .trackScreenView(.houseworkImageViewer)
    }

}

// MARK: - プレゼンテーションロジック

private extension HouseworkImageViewerScreen {

    var imageError: Binding<HouseworkImageError?> {
        .init(
            get: { viewModel.state.imageError },
            set: { error in
                if error == nil {
                    viewModel.send(.imageErrorDismissed)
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
