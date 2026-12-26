//
//  SettingHosting.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// 設定画面と、そこで外に向けて行ったこと
///
/// 規約のページを開く・サインアウトする・退会するといった、画面の外で起きることは、CLIでは代役が数えて見せる。
@MainActor
public protocol SettingHosting: AnyObject {

    var setting: SettingViewModel { get }
    /// 外部のブラウザで開いたページ（開いた順）
    var openedExternalPages: [SettingExternalPage] { get }
    /// サインアウトした回数
    var signOutCount: Int { get }
    /// 退会した回数
    var deletedAccountCount: Int { get }

}

/// 設定画面の「通知設定」と、そこから開いた設定アプリ
@MainActor
public protocol SettingNotificationHosting: AnyObject {

    var notification: SettingNotificationViewModel { get }
    /// 設定アプリの通知の設定を開いた回数
    var openedNotificationSettingsCount: Int { get }
    /// 設定アプリのこのアプリの設定を開いた回数（Live Activityの許可の案内から）
    var openedSystemSettingsCount: Int { get }

}
