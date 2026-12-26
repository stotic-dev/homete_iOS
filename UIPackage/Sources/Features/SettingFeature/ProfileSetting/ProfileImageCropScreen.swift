//
//  ProfileImageCropScreen.swift
//  UIPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import SettingFeatureUI
import SwiftUI

extension View {

    /// 写真を選んだら、プロフィール画像にする範囲を決める画面を全画面で出す。閉じたら範囲を決めるのをやめる
    func profileImageCropCover(_ viewModel: ProfileSettingViewModel) -> some View {
        #if os(iOS)
        fullScreenCover(
            item: .init {
                viewModel.state.cropping
            } set: { cropping in
                if cropping == nil {
                    viewModel.send(.cropCancelled)
                }
            }
        ) { cropping in
            ProfileImageCropScreen(cropping: cropping, viewModel: viewModel)
        }
        #else
        self
        #endif
    }

}

/// プロフィール画像にする範囲を決める画面
///
/// 範囲は`ProfileSettingViewModel`が持ち、ここでは画像を読み込んで出し、操作を`send(_:)`するだけにする
struct ProfileImageCropScreen: View {

    /// 出したときの写真と範囲。閉じている途中に`ProfileSettingViewModel`の範囲が消えても、閉じきるまで出し続ける
    let cropping: ProfileImageCropping
    let viewModel: ProfileSettingViewModel

    @State var image: CGImage?

    var body: some View {
        NavigationStack {
            ProfileImageCropView(
                image: image,
                crop: cropping.crop,
                onChangeCrop: { viewModel.send(.cropChanged($0)) },
                onTapCancel: { viewModel.send(.cropCancelled) },
                onTapDone: { viewModel.send(.cropConfirmed) }
            )
        }
        .task(id: cropping.id) {
            image = await ProfileImageProcessor.loadSourceImage(from: cropping.source.data)
        }
        .trackScreenView(.profileImageCrop)
    }

}
