//
//  ProfileImageProcessorTest.swift
//  LocalPackage
//

#if canImport(CoreGraphics)
import CoreGraphics
import Foundation
@testable import HometeDomain
import ImageIO
import Testing
import UniformTypeIdentifiers

struct ProfileImageProcessorTest {

    /// 書き出した画像のうち、検証したい性質
    struct SourceOutcome: Equatable {

        let data: Data
        let width: Int
        let height: Int

    }

    struct ImageSummary: Equatable {

        let typeIdentifier: String
        let width: Int
        let height: Int
        /// 真ん中の画素が、赤・青のどちらに近いか
        let centerColor: Color

    }

    enum Color {

        case red
        case blue

    }

    @Test("選んだ写真は元のデータのまま持ち、範囲を決める画像は長辺2,048pxまでの大きさで読む")
    func makeSource_resizesToSourceMaxPixelSize() async throws {
        // Arrange

        let data = try Self.makeHalfRedHalfBluePNG(width: 4000, height: 3000)

        // Act

        let actual = try await ProfileImageProcessor.makeSource(from: data)

        // Assert

        // `ProfileImageSource`の等しさは選んだ写真ごとのIDで決まるので、IDのほかの中身を比べる
        let source = SourceOutcome(data: actual.data, width: actual.width, height: actual.height)
        #expect(source == SourceOutcome(data: data, width: 2048, height: 1536))
    }

    @Test(
        "決めた範囲を切り抜き、一辺512pxのJPEGにする",
        arguments: [
            // 右端へ寄せると、右半分の青だけが入る
            (ProfileImageCrop.maxZoom, 10000.0, Color.blue),
            // 左端へ寄せると、左半分の赤だけが入る
            (ProfileImageCrop.maxZoom, -10000.0, Color.red),
        ]
    )
    func makeUploadData_cropsToRange(zoom: Double, moveX: Double, expectedColor: Color) async throws {
        // Arrange

        let source = try await ProfileImageProcessor.makeSource(
            from: Self.makeHalfRedHalfBluePNG(width: 4000, height: 3000)
        )
        let crop = ProfileImageCrop(imageWidth: source.width, imageHeight: source.height)
            .zoomed(by: zoom)
            .moved(x: moveX, y: 0)

        // Act

        let actual = try await ProfileImageProcessor.makeUploadData(from: source, crop: crop)

        // Assert

        #expect(try Self.summary(of: actual) == ImageSummary(
            typeIdentifier: UTType.jpeg.identifier,
            width: 512,
            height: 512,
            centerColor: expectedColor
        ))
    }

    @Test("画像として読めないデータは、読めない失敗にする")
    func makeSource_invalidData_throwsUnreadable() async {
        // Act

        let actual = await #expect(throws: HouseworkImageError.self) {
            try await ProfileImageProcessor.makeSource(from: Data([0x00, 0x01]))
        }

        // Assert

        #expect(actual == .unreadable)
    }

}

private extension ProfileImageProcessorTest {

    struct ImageCreationError: Error {}

    /// 左半分が赤、右半分が青のPNGを作る
    static func makeHalfRedHalfBluePNG(width: Int, height: Int) throws -> Data {
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw ImageCreationError() }
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: width / 2, y: 0, width: width - width / 2, height: height))
        guard let image = context.makeImage() else { throw ImageCreationError() }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output as CFMutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else { throw ImageCreationError() }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw ImageCreationError() }
        return output as Data
    }

    static func summary(of data: Data) throws -> ImageSummary {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let typeIdentifier = CGImageSourceGetType(source) as String?,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw ImageCreationError() }
        return try .init(
            typeIdentifier: typeIdentifier,
            width: image.width,
            height: image.height,
            centerColor: centerColor(of: image)
        )
    }

    /// 真ん中の1画素を描いて、赤・青のどちらが強いかを見る
    static func centerColor(of image: CGImage) throws -> Color {
        var pixel = [UInt8](repeating: 0, count: 4)
        let isDrawn = pixel.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(
                image,
                in: CGRect(x: -image.width / 2, y: -image.height / 2, width: image.width, height: image.height)
            )
            return true
        }
        guard isDrawn else { throw ImageCreationError() }
        return pixel[0] > pixel[2] ? .red : .blue
    }

}
#endif
