//
//  TestImageData.swift
//  LocalPackage
//

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// 画像として読める小さなデータ。選んだ写真の代わりに使う
enum TestImageData {

    /// 縦横`size`pxの、塗りつぶしたPNG
    static func png(size: Int = 4) -> Data {
        let context = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.setFillColor(CGColor(red: 1, green: 0.5, blue: 0, alpha: 1))
        context?.fill(CGRect(x: 0, y: 0, width: size, height: size))
        let data = NSMutableData()
        guard let image = context?.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { return Data() }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

}
