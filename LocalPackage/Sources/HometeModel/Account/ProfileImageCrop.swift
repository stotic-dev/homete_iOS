//
//  ProfileImageCrop.swift
//  LocalPackage
//

/// プロフィール画像にする範囲
///
/// 画像の上に正方形の切り抜き枠（画面では円で見せる）を置く。拡大率1は、枠が画像の短辺いっぱいの大きさ。
/// 枠が画像からはみ出さないよう、拡大率と位置はいつも範囲の中に丸める。
/// 座標は、向きを反映した画像（`ProfileImageSource`の`width`・`height`）のピクセルで、左上が原点。
public struct ProfileImageCrop: Equatable, Sendable {

    /// 拡大できる上限
    public static let maxZoom = 5.0

    public let imageWidth: Double
    public let imageHeight: Double
    /// 拡大率。1（枠が短辺いっぱい）から`maxZoom`まで
    public let zoom: Double
    /// 枠の中心のx座標
    public let centerX: Double
    /// 枠の中心のy座標
    public let centerY: Double

    /// 枠を短辺いっぱいの大きさにして、画像の真ん中に置く
    public init(imageWidth: Int, imageHeight: Int) {
        self.init(
            imageWidth: Double(imageWidth),
            imageHeight: Double(imageHeight),
            zoom: 1,
            centerX: Double(imageWidth) / 2,
            centerY: Double(imageHeight) / 2
        )
    }

    /// 拡大率と位置を範囲の中に丸めて作る
    public init(imageWidth: Double, imageHeight: Double, zoom: Double, centerX: Double, centerY: Double) {
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.zoom = min(max(zoom, 1), Self.maxZoom)
        let halfSide = min(imageWidth, imageHeight) / self.zoom / 2
        self.centerX = min(max(centerX, halfSide), imageWidth - halfSide)
        self.centerY = min(max(centerY, halfSide), imageHeight - halfSide)
    }

    /// 丸めずに、渡した値のまま作る。範囲の中に収まっているとわかっている値（テストの期待値など）に使う
    init(storedImageWidth imageWidth: Double, imageHeight: Double, zoom: Double, centerX: Double, centerY: Double) {
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.zoom = zoom
        self.centerX = centerX
        self.centerY = centerY
    }

    /// 枠の一辺
    public var side: Double {
        min(imageWidth, imageHeight) / zoom
    }

    /// 枠の左上のx座標
    public var originX: Double {
        centerX - side / 2
    }

    /// 枠の左上のy座標
    public var originY: Double {
        centerY - side / 2
    }

    /// 枠の中心を保ったまま、拡大率を`factor`倍にする（ピンチ）
    public func zoomed(by factor: Double) -> Self {
        .init(imageWidth: imageWidth, imageHeight: imageHeight, zoom: zoom * factor, centerX: centerX, centerY: centerY)
    }

    /// 枠を動かす（ドラッグ）。画像を右へ動かすと、枠は画像の上で左へ動く
    /// - Parameters:
    ///   - x: 枠を動かす量（ピクセル）
    ///   - y: 枠を動かす量（ピクセル）
    public func moved(x: Double, y: Double) -> Self {
        .init(imageWidth: imageWidth, imageHeight: imageHeight, zoom: zoom, centerX: centerX + x, centerY: centerY + y)
    }

}
