//
//  PendingProfileImageComponent.swift
//  UIPackage
//

import HometeAppCore
import HometeDomain
import HometeUI
import SwiftUI

/// 切り抜いた、まだ保存していないプロフィール画像を丸く表示する
struct PendingProfileImageComponent: View {

    @Environment(\.displayScale) var displayScale

    let image: PendingProfileImage
    let diameter: CGFloat

    @State var cgImage: CGImage?

    var body: some View {
        ProfileIcon(image: cgImage, diameter: diameter)
            .task(id: image) {
                // 表示する大きさに合わせて縮小して読み込む
                let loaded = await HouseworkImageProcessor.loadImage(
                    from: image.data,
                    maxPixelSize: Int(diameter * displayScale)
                )
                // 読んでいる間に切り抜き直した画像に変わったら、前の画像で上書きしない
                guard !Task.isCancelled else { return }
                cgImage = loaded
            }
    }

}
