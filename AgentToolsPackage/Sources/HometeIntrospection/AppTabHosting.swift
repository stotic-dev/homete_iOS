//
//  AppTabHosting.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// ログイン後のタブの画面（iOSの`AppTabView`）
///
/// タブの選択と招待リンクの参加画面は`AppTabViewModel`が決める。タブの中身（ダッシュボード・家事ボード）と
/// 参加画面のViewModelを作る・手放すのは代役が受け持つ（実装は`HometeScenarioSupport`）
@MainActor
public protocol AppTabHosting: AnyObject {

    var tab: AppTabViewModel { get }
    /// 出している招待リンクの参加画面のViewModel。出していなければ`nil`
    var join: CohabitantJoinViewModel? { get }

    /// タブの中身。iOSの`TabView`と同じく、初めて選んだときに作り、タブを切り替えても手放さない
    func tabRoot(_ tab: TabType) -> AgentSession.Root
    /// 作ってあるタブの中身。まだ一度も選んでいなければ`nil`
    func madeTabRoot(_ tab: TabType) -> AgentSession.Root?
    /// 招待リンクを開く（iOSではユニバーサルリンクを受けて`PendingInvitationStore`へ渡す）
    func openInvitationLink()

}
