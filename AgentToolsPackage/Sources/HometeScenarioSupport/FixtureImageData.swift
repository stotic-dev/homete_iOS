//
//  FixtureImageData.swift
//  AgentToolsPackage
//

import Foundation

/// フォトライブラリ・カメラで選んだ写真の代わりに渡す、画像として読める小さなデータ
enum FixtureImageData {

    /// 縦横4pxの、塗りつぶしたPNG
    ///
    /// CLI・行動テストはLinuxでも動くので、CoreGraphics・ImageIOで描かずに、できあがったPNGのバイト列を持つ（doc/adr/0080）
    static let png = Data(base64Encoded: pngBase64) ?? Data()

}

private extension FixtureImageData {

    static let pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAYAAACp8Z5+"
        + "AAAAEklEQVR42mP438DwHxkzkC4AAFBPJ+ERcipZAAAAAElFTkSuQmCC"

}
