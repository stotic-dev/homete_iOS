//
//  DebugMenuHosting.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore

/// 設定画面のデバッグメニューと、そこで端末・サーバーに頼んだこと
///
/// 退会・Live Activityの開始・チュートリアルの開始といった画面の外で起きることは、CLIでは代役が数えて見せる。
@MainActor
public protocol DebugMenuHosting: AnyObject {

    var debugMenu: DebugMenuViewModel { get }
    /// 頼んだこと（数えたもの）
    var effects: DebugMenuSnapshot.Effects { get }
    /// アプリの評価の記録の「使い始めた日」から何日経ったかを数える基準の日時
    var now: Date { get }

}
