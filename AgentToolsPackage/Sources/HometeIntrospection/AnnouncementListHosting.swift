//
//  AnnouncementListHosting.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// お知らせの一覧を開く元の画面（ダッシュボードのベル）の代役
///
/// iOSではベルを押すと`HomeView`が一覧のシートを出す。`HomeView`はまだViewModelになっていないので、
/// CLI・行動テストでは代役がシートを出す・閉じることを受け持つ（実装は`HometeScenarioSupport`）
@MainActor
public protocol AnnouncementListHosting: AnyObject {

    /// ベルのバッジと一覧が使うお知らせ
    var announcementStore: AnnouncementStore { get }
    /// 出しているお知らせの一覧のViewModel。閉じていれば`nil`
    var list: AnnouncementListViewModel? { get }

    /// ベルを押して、お知らせの一覧を出す
    func openList()
    /// 一覧のシートを下へスワイプして閉じる
    func dismissList()

}
