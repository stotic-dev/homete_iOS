//
//  HouseworkImageUpload+Loading.swift
//  LocalPackage
//

import Foundation
import HometeDomain

public extension HouseworkImageUpload {

    /// 選んだ画像を読み込み、上げられる大きさに縮小・圧縮する
    ///
    /// 家事詳細の画像の欄と、家事の登録シートが使う。画像IDは呼び出し側で振り直す。
    /// - Parameter originals: 受け取った画像を読み込む処理（選んだ順）。読み込めなかった画像は`nil`を返し、飛ばす
    nonisolated static func loadForUpload(
        _ originals: [@Sendable () async -> Data?]
    ) async throws -> [HouseworkImageUpload] {
        #if canImport(CoreGraphics)
        try await HouseworkImageUpload.make(loading: originals)
        #else
        // LinuxにはCoreGraphics・ImageIOが無く縮小できないので、CLI・行動テストでは読み込んだデータをそのまま上げる（doc/adr/0080）
        var uploads: [HouseworkImageUpload] = []
        for load in originals {
            guard let original = await load() else { continue }
            uploads.append(.init(id: "", data: original))
        }
        return uploads
        #endif
    }

}
