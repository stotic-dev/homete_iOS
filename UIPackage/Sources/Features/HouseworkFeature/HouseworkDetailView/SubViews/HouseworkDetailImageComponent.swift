//
//  HouseworkDetailImageComponent.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// 家事詳細の画像の欄
///
/// 状態と操作は`HouseworkDetailImageViewModel`が持ち、ここでは画像を選ぶ画面・拡大表示・ペイウォール・アラートの表示をつなぐ。
struct HouseworkDetailImageComponent: View {

    @Environment(\.routeResolver) var router

    let viewModel: HouseworkDetailImageViewModel

    var body: some View {
        HouseworkImageSectionContent(
            images: viewModel.images,
            addState: viewModel.addState,
            isCameraAvailable: CameraPicker.isAvailable,
            thumbnailAccessibilityLabel: .localized("画像を拡大して見る"),
            layout: .carousel,
            onTapImage: { viewModel.send(.imageTapped($0)) },
            onTapAdd: { viewModel.send(.addTapped($0)) },
            onTapPremium: { viewModel.send(.premiumTapped) },
            thumbnail: { image in
                HouseworkImageComponent(
                    source: .stored(image),
                    maxPixelSize: Self.thumbnailPixelSize,
                    contentMode: .fill
                )
            }
        )
        .houseworkImagePicker(source: pickSource, maxSelectionCount: viewModel.remainingCount) { originals in
            viewModel.send(.imagesPicked(originals))
        }
        .fullScreenCoverOnIOS(isPresented: isPresentedViewer) {
            if let viewerImageId = viewModel.state.viewerImageId {
                HouseworkImageViewerScreen(
                    images: viewModel.images,
                    initialId: viewerImageId,
                    deletableIds: viewModel.deletableIds,
                    onDelete: { image in try await viewModel.deleteImage(image) }
                )
            }
        }
        .fullScreenCoverOnIOS(isPresented: isPresentedPaywall) {
            router.resolve(.paywall(step: .houseworkImage))
        }
        .houseworkImageErrorAlert(imageError)
    }

}

// MARK: - 表示内容

private extension HouseworkDetailImageComponent {

    /// 1枚のときは画面の幅いっぱい（iPhoneで約330pt）に出すので、3倍の画面でもぼやけない大きさで読み込む
    static var thumbnailPixelSize: Int {
        1000
    }

    /// 画像を選ぶ画面の表示状態。閉じたこともViewModelへ伝える
    var pickSource: Binding<HouseworkImagePickSource?> {
        .init(
            get: { viewModel.state.pickSource },
            set: { source in
                if source == nil {
                    viewModel.send(.pickerDismissed)
                }
            }
        )
    }

    var isPresentedViewer: Binding<Bool> {
        .init(
            get: { viewModel.state.viewerImageId != nil },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.viewerDismissed)
                }
            }
        )
    }

    var isPresentedPaywall: Binding<Bool> {
        .init(
            get: { viewModel.state.isPresentedPaywall },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.paywallDismissed)
                }
            }
        )
    }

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

}
