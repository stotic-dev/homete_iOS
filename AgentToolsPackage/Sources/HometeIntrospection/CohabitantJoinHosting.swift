//
//  CohabitantJoinHosting.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// 招待リンクからグループに参加する画面（シート）を開く元の画面の代役
///
/// iOSでは、招待リンクを開くと`AppTabView`（オンボーディング中なら`PartnerRegistrationScreen`）がシートを出す。
/// どちらもまだViewModelになっていないので、CLI・行動テストでは代役がシートを出す・閉じることを受け持つ（実装は`HometeScenarioSupport`）
@MainActor
public protocol CohabitantJoinHosting: AnyObject {

    /// 本人のアカウント。参加できたら、グループのIDが入る
    var accountStore: AccountStore { get }
    /// 出している参加の画面のViewModel。閉じていれば`nil`
    var join: CohabitantJoinViewModel? { get }

    /// 招待リンクを開いて、参加の画面を出す
    func openJoin()
    /// 参加の画面を下へスワイプして閉じる
    func dismissJoin()

}
