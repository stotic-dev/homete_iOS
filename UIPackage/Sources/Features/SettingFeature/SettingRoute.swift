//
//  SettingRoute.swift
//  homete
//

import HometeUI
import SettingFeatureUI
import SwiftUI

enum SettingRoute: Hashable {

    /// ライセンス一覧画面
    case licenseList
    /// ライセンス詳細画面
    case licenseDetail(OSSLicense)
    /// プロフィール設定画面（ユーザー名とプロフィール画像）
    case profileSetting
    /// サブスクリプション管理画面
    case subscriptionManagement
    /// 通知設定画面（権限が無い場合は権限の案内、ある場合はふりかえり通知の設定）
    case notificationPermission
    /// 問い合わせの一覧画面
    case inquiryList
    /// 問い合わせの詳細画面（メッセージ履歴と追加の送信）
    case inquiryDetail(inquiryId: String)
    #if DEBUG
    /// デバッグメニュー画面
    case debugMenu
    #endif

}

extension EnvironmentValues {

    @Entry var settingNavigationPath = AppNavigationPath<SettingRoute>()

}
