//
//  ProfileIcon.swift
//  LocalPackage
//

import CoreGraphics
import HometeModel
import HometeResources
import SwiftUI

/// ユーザーのプロフィール画像を丸く切り抜いて表示する
///
/// 画像が無い（未登録・読み込み中・読み込めなかった）ときは、人のアイコンを丸い台座に載せた既定の表示にする。
public struct ProfileIcon: View {

    let image: CGImage?
    let diameter: CGFloat

    /// - Parameters:
    ///   - image: 表示する画像。`nil`なら既定のアイコン
    ///   - diameter: 円の直径。既定は`PedestalIcon`と同じ大きさ
    public init(image: CGImage?, diameter: CGFloat = 40) {
        self.image = image
        self.diameter = diameter
    }

    public var body: some View {
        content
            .frame(width: diameter, height: diameter)
            .clipShape(Circle())
    }

}

// MARK: - UI定義

private extension ProfileIcon {

    @ViewBuilder
    var content: some View {
        if let image {
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFill()
        } else {
            Image(systemName: "person.fill")
                .resizable()
                .scaledToFit()
                .padding(diameter * 0.25)
                .foregroundStyle(.textPrimary)
                .background(.fillAccentSubtle)
        }
    }

}

#if DEBUG
public extension ProfileIcon {

    /// Preview用の、保存先から表示する画像。保存先があれば写真の代わりの画像を、無ければ既定のアイコンを出す
    ///
    /// UIのみのViewの、プロフィール画像を差し込む`@ViewBuilder`の引数に渡す。
    static func preview(storagePath: String?, diameter: CGFloat) -> ProfileIcon {
        ProfileIcon(image: storagePath.map { _ in .makeForPreview(width: 160, height: 160) }, diameter: diameter)
    }

}
#endif

#Preview("ProfileIcon_未登録", traits: .sizeThatFitsLayout) {
    HStack(spacing: .space16) {
        ProfileIcon(image: nil)
        ProfileIcon(image: nil, diameter: 64)
    }
    .padding(.space16)
}
