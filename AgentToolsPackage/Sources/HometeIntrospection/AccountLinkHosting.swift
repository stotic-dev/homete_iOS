//
//  AccountLinkHosting.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// アカウント連携の画面を開く元の画面
///
/// iOSではオンボーディング・全画面（匿名のままグループに参加している）・やることリスト・設定・Paywallの前から開く。
/// どれもまだViewModelになっていないので、CLI・行動テストでは代役を置く
@MainActor
public protocol AccountLinkHosting: AnyObject {

    /// 今の認証の状態。連携すると匿名でなくなる
    var accountAuthStore: AccountAuthStore { get }
    /// 出しているアカウント連携の画面。出していなければnil
    var accountLink: AccountLinkViewModel? { get }
    /// 最後にアカウント連携の画面を閉じた理由。まだ閉じていなければnil
    var lastFinish: AccountLinkFinish? { get }

    /// アカウント連携の画面を出す
    func openAccountLink()

}

/// アカウント連携の画面を閉じた理由
public enum AccountLinkFinish: String, Codable, Equatable, Sendable {

    /// 連携した、または既存のアカウントへ切り替えた
    case completed
    /// 連携せずに閉じるボタンで閉じた
    case closed

}
