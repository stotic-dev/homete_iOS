//
//  ScreenLayer.swift
//  AgentToolsPackage
//

/// 重ねて出している画面の1つ（`AppSnapshot.screenStack`の要素）
public struct ScreenLayer: Codable, Equatable, Sendable {

    /// 画面の出し方
    public enum Presentation: String, Codable, Sendable {

        /// 一番下の画面
        case root
        /// 下の画面からpushで開いた画面
        case push
        /// 下の画面からシートで出した画面
        case sheet
        /// 下の画面から全画面で出した画面
        case fullScreen

    }

    /// その画面で今出ている画面（その画面の中のシートを出していれば、シートの名前）
    public var screen: ScreenName
    public var presentation: Presentation

    public init(screen: ScreenName, presentation: Presentation) {
        self.screen = screen
        self.presentation = presentation
    }

}
