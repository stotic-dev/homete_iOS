//
//  ProfileImageCropView.swift
//  UIPackage
//

import CoreGraphics
import HometeModel
import HometeUI
import SwiftUI

/// プロフィール画像にする範囲を決める画面
///
/// プロフィール画像と同じ円の枠を真ん中に置き、ピンチで拡大・縮小、ドラッグで位置を動かす。
/// 指を離したら`onChangeCrop`で範囲を伝える。範囲は`ProfileImageCrop`が画像からはみ出さないよう丸める。
/// - Note: 「完了」で切り抜いた画像をプレビューに出すだけで、保存はプロフィール設定の保存ボタンで行う
public struct ProfileImageCropView: View {

    /// 範囲を決める画像。読み込んでいる間は`nil`
    let image: CGImage?
    let crop: ProfileImageCrop
    let onChangeCrop: (ProfileImageCrop) -> Void
    let onTapCancel: () -> Void
    let onTapDone: () -> Void

    /// ピンチしている途中の倍率
    @State var gestureZoom = 1.0
    /// ドラッグしている途中の移動量（ポイント）
    @State var gestureTranslation = CGSize.zero

    public init(
        image: CGImage?,
        crop: ProfileImageCrop,
        onChangeCrop: @escaping (ProfileImageCrop) -> Void,
        onTapCancel: @escaping () -> Void,
        onTapDone: @escaping () -> Void
    ) {
        self.image = image
        self.crop = crop
        self.onChangeCrop = onChangeCrop
        self.onTapCancel = onTapCancel
        self.onTapDone = onTapDone
    }

    public var body: some View {
        GeometryReader { proxy in
            let diameter = Self.cropDiameter(in: proxy.size)
            ZStack {
                if let image {
                    croppingImage(image, diameter: diameter)
                } else {
                    ProgressView()
                }
                cropFrame(diameter: diameter)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(cropGesture(diameter: diameter))
        }
        .clipped()
        .background(.backgroundScreen)
        .navigationTitle(.localized("位置と大きさを調整"))
        .inlineNavigationBarTitleDisplayMode()
        .leadingToolbarItem {
            NavigationBarButton(label: .close) {
                onTapCancel()
            }
        }
        .trailingToolbarItem {
            NavigationBarPrimaryActionButton(systemImage: "checkmark") {
                onTapDone()
            }
            .foregroundStyle(.textOnAccent)
            .disabled(image == nil)
            .accessibilityLabel(.localized("完了"))
        }
    }

}

// MARK: - UI定義

private extension ProfileImageCropView {

    /// 円の枠の直径。画面の短辺から左右の余白を除いた大きさ
    static func cropDiameter(in size: CGSize) -> CGFloat {
        max(min(size.width, size.height) - .space32 * 2, 1)
    }

    /// 枠の中に範囲（`displayedCrop`）が収まるよう、画像を拡大して置く
    func croppingImage(_ image: CGImage, diameter: CGFloat) -> some View {
        let displayed = displayedCrop(diameter: diameter)
        let scale = diameter / displayed.side
        return Image(decorative: image, scale: 1)
            .resizable()
            .frame(width: displayed.imageWidth * scale, height: displayed.imageHeight * scale)
            .offset(
                x: (displayed.imageWidth / 2 - displayed.centerX) * scale,
                y: (displayed.imageHeight / 2 - displayed.centerY) * scale
            )
            .accessibilityHidden(true)
    }

    /// 枠の外を暗くし、プロフィール画像と同じ円の枠を見せる
    func cropFrame(diameter: CGFloat) -> some View {
        ZStack {
            Rectangle()
                .fill(.black.opacity(0.5))
                .reverseMask {
                    Circle()
                        .frame(width: diameter, height: diameter)
                }
            Circle()
                .stroke(.white, lineWidth: 1)
                .frame(width: diameter, height: diameter)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

}

// MARK: - プレゼンテーションロジック

private extension ProfileImageCropView {

    /// 決めた範囲に、ピンチ・ドラッグしている途中の分を足した範囲
    func displayedCrop(diameter: CGFloat) -> ProfileImageCrop {
        let zoomed = crop.zoomed(by: gestureZoom)
        // 画像を指と同じ向きに動かすので、枠は画像の上で逆向きに動く
        let pixelsPerPoint = zoomed.side / diameter
        return zoomed.moved(
            x: -gestureTranslation.width * pixelsPerPoint,
            y: -gestureTranslation.height * pixelsPerPoint
        )
    }

    func cropGesture(diameter: CGFloat) -> some Gesture {
        SimultaneousGesture(
            MagnifyGesture()
                .onChanged { gestureZoom = $0.magnification },
            DragGesture()
                .onChanged { gestureTranslation = $0.translation }
        )
        // ピンチとドラッグが同時に終わっても範囲を決めるのは1回だけにする。
        // それぞれで決めると、2回目が途中の分を戻した後の値で範囲を上書きし、動かす前に戻ってしまう
        .onEnded { _ in finishGesture(diameter: diameter) }
    }

    /// 指を離したら、途中の分を含めた範囲を伝え、途中の分を戻す
    func finishGesture(diameter: CGFloat) {
        let crop = displayedCrop(diameter: diameter)
        gestureZoom = 1
        gestureTranslation = .zero
        onChangeCrop(crop)
    }

}

private extension View {

    /// `mask`の形の部分だけをくり抜く
    func reverseMask(@ViewBuilder _ mask: () -> some View) -> some View {
        self.mask {
            Rectangle()
                .overlay {
                    mask()
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
        }
    }

}

#if DEBUG
#Preview("ProfileImageCropView_横長の写真") {
    NavigationStack {
        ProfileImageCropView(
            image: .makeForPreview(width: 400, height: 300),
            crop: .init(imageWidth: 400, imageHeight: 300),
            onChangeCrop: { _ in },
            onTapCancel: {},
            onTapDone: {}
        )
    }
}

#Preview("ProfileImageCropView_拡大して右下へ動かした") {
    NavigationStack {
        ProfileImageCropView(
            image: .makeForPreview(width: 300, height: 400),
            crop: ProfileImageCrop(imageWidth: 300, imageHeight: 400).zoomed(by: 2).moved(x: 100, y: 200),
            onChangeCrop: { _ in },
            onTapCancel: {},
            onTapDone: {}
        )
    }
}
#endif
