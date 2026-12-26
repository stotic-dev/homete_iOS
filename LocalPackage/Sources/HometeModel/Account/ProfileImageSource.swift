//
//  ProfileImageSource.swift
//  LocalPackage
//

import Foundation

/// プロフィール画像にするために選んだ写真。ここから範囲（`ProfileImageCrop`）を決めて切り抜く
public struct ProfileImageSource: Equatable, Sendable {

    /// 同じ写真を続けて選んでも、別のものとして扱うためのID
    public let id: UUID
    /// 選んだ写真のデータ（HEIC・JPEG・PNGなど）
    public let data: Data
    /// 切り抜きに使う、向きを反映して縮小した画像の幅（ピクセル）
    public let width: Int
    /// 切り抜きに使う、向きを反映して縮小した画像の高さ（ピクセル）
    public let height: Int

    public init(id: UUID = UUID(), data: Data, width: Int, height: Int) {
        self.id = id
        self.data = data
        self.width = width
        self.height = height
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
    }

}
