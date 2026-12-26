//
//  ProfileIconResolver.swift
//  LocalPackage
//

import HometeModel
import SwiftUI

/// プロフィール画像の保存先から、丸いプロフィール画像のViewを作る
///
/// 画像の読み込みにはClient（`HometeDomain`）が要るが、UIのみのモジュール（`HometeUI`・`XxxFeatureUI`）は
/// `HometeDomain`に依存しない。読み込む実装はアプリのルート（`AppRoot`）から差し込み、
/// 差し込まれていないプレビューでは、保存先があれば仮の画像・無ければ既定のアイコンを出す。
public struct ProfileIconResolver: Sendable {

    private var _resolve: @MainActor @Sendable (_ storagePath: String?, _ diameter: CGFloat) -> AnyView

    public init(
        @ViewBuilder resolve: @escaping @MainActor @Sendable (_ storagePath: String?, _ diameter: CGFloat) -> some View
    ) {
        _resolve = { AnyView(resolve($0, $1)) }
    }

    @MainActor
    public func resolve(storagePath: String?, diameter: CGFloat) -> some View {
        _resolve(storagePath, diameter)
    }

}

public extension EnvironmentValues {

    @Entry var profileIconResolver: ProfileIconResolver = .preview

}

public extension ProfileIconResolver {

    static let preview = ProfileIconResolver { storagePath, diameter in
        #if DEBUG && canImport(CoreGraphics)
        ProfileIcon(image: storagePath.map { _ in .makeForPreview(width: 160, height: 160) }, diameter: diameter)
        #else
        ProfileIcon(image: nil, diameter: diameter)
        #endif
    }

}

/// 保存先のプロフィール画像を丸く表示する。画像が未登録なら既定のアイコンを出す
public struct StoredProfileIcon: View {

    @Environment(\.profileIconResolver) var resolver

    /// 画像の保存先。未登録なら`nil`
    let storagePath: String?
    let diameter: CGFloat

    public init(storagePath: String?, diameter: CGFloat) {
        self.storagePath = storagePath
        self.diameter = diameter
    }

    public var body: some View {
        resolver.resolve(storagePath: storagePath, diameter: diameter)
    }

}
