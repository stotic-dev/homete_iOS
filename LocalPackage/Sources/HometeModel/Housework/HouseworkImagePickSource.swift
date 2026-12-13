//
//  HouseworkImagePickSource.swift
//  LocalPackage
//

/// 画像をどこから選ぶか
public enum HouseworkImagePickSource: Identifiable, Sendable {

    /// フォトライブラリから選ぶ
    case library
    /// カメラで撮る
    case camera

    public var id: Self {
        self
    }

}
