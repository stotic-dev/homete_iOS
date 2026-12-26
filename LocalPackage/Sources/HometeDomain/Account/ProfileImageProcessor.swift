//
//  ProfileImageProcessor.swift
//  LocalPackage
//

// CoreGraphics・ImageIOはAppleのプラットフォームにしか無いため、Linux（CLI・行動テスト）ではビルドしない（doc/adr/0080）
#if canImport(CoreGraphics)
import CoreGraphics
import Foundation

/// プロフィール画像にする写真の読み込みと、決めた範囲での切り抜き
///
/// 選んだ写真を長辺`sourceMaxPixelSize`に縮小した画像の上で範囲（`ProfileImageCrop`）を決め、
/// 同じ大きさに読み直して切り抜く。上げる画像は一辺`outputPixelSize`の正方形のJPEGで、
/// メタデータは書き出さない（家事の画像と同じ。ADR-0067）。
public enum ProfileImageProcessor {

    /// 範囲を決める画像の長辺の最大ピクセル数
    public static let sourceMaxPixelSize = 2048
    /// 上げる画像の一辺のピクセル数
    public static let outputPixelSize = 512
    /// 上げる画像のJPEGの画質
    static let compressionQuality = 0.8

    /// 選んだ写真を、範囲を決められる画像として読む（メインスレッドの外で行う）
    /// - Throws: 画像として読めない場合は`HouseworkImageError.unreadable`
    @concurrent
    public static func makeSource(from data: Data) async throws -> ProfileImageSource {
        guard let image = makeSourceImage(from: data) else {
            throw HouseworkImageError.unreadable
        }
        return ProfileImageSource(data: data, width: image.width, height: image.height)
    }

    /// 範囲を決める画面に出す画像（メインスレッドの外で行う）。座標は`ProfileImageSource`の大きさと同じ
    @concurrent
    public static func loadSourceImage(from data: Data) async -> CGImage? {
        makeSourceImage(from: data)
    }

    /// 決めた範囲で切り抜き、上げる画像にする（メインスレッドの外で行う）
    /// - Throws: 画像として読めない・書き出せない場合は`HouseworkImageError.unreadable`
    @concurrent
    public static func makeUploadData(from source: ProfileImageSource, crop: ProfileImageCrop) async throws -> Data {
        let rect = CGRect(x: crop.originX, y: crop.originY, width: crop.side, height: crop.side).integral
        guard let image = makeSourceImage(from: source.data),
              let cropped = image.cropping(to: rect),
              let output = drawnOnWhite(cropped),
              let jpeg = HouseworkImageProcessor.makeJPEG(output, quality: compressionQuality) else {
            throw HouseworkImageError.unreadable
        }
        return jpeg
    }

}

private extension ProfileImageProcessor {

    static func makeSourceImage(from data: Data) -> CGImage? {
        HouseworkImageProcessor.makeImage(from: data, maxPixelSize: sourceMaxPixelSize)
    }

    /// 一辺`outputPixelSize`の、白い背景に描いた透過を持たない画像にする
    static func drawnOnWhite(_ image: CGImage) -> CGImage? {
        guard let context = CGContext(
            data: nil,
            width: outputPixelSize,
            height: outputPixelSize,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: outputPixelSize, height: outputPixelSize)
        context.interpolationQuality = .high
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(rect)
        context.draw(image, in: rect)
        return context.makeImage()
    }

}
#endif
