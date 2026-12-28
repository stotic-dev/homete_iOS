//
//  SettingSnapshot.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 設定画面（メニュー）
public struct SettingSnapshot: Codable, Equatable, Sendable {

    /// メニューに並べる項目（並べる順）
    public var menuItems: [String]
    public var unreadInquiryCount: Int
    /// pushで開いている画面（積んだ順）。`inquiryDetail:<ID>`・`licenseDetail:<ID>`はIDを添える
    public var path: [String]
    /// 全画面で出している画面（`houseworkTemplate`・`frequentHousework`・`paywall`）
    public var fullScreen: String?
    /// 出している確認のアラート（`logoutConfirm`・`accountDeletionConfirm`）
    public var alert: String?
    /// 共有シートで共有している招待のトークン
    public var sharingInvitation: String?
    public var isPresentedAccountLink: Bool
    public var isPresentedProfileSetting: Bool
    public var isProcessing: Bool
    public var error: String?
    /// 閉じるボタンで設定画面を閉じたか
    public var isDismissed: Bool
    /// 外部のブラウザで開いたページ（`termsOfService`・`privacyPolicy`）
    public var openedExternalPages: [String]
    public var signOutCount: Int
    public var deletedAccountCount: Int

    public init(
        menuItems: [String],
        unreadInquiryCount: Int = 0,
        path: [String] = [],
        fullScreen: String? = nil,
        alert: String? = nil,
        sharingInvitation: String? = nil,
        isPresentedAccountLink: Bool = false,
        isPresentedProfileSetting: Bool = false,
        isProcessing: Bool = false,
        error: String? = nil,
        isDismissed: Bool = false,
        openedExternalPages: [String] = [],
        signOutCount: Int = 0,
        deletedAccountCount: Int = 0
    ) {
        self.menuItems = menuItems
        self.unreadInquiryCount = unreadInquiryCount
        self.path = path
        self.fullScreen = fullScreen
        self.alert = alert
        self.sharingInvitation = sharingInvitation
        self.isPresentedAccountLink = isPresentedAccountLink
        self.isPresentedProfileSetting = isPresentedProfileSetting
        self.isProcessing = isProcessing
        self.error = error
        self.isDismissed = isDismissed
        self.openedExternalPages = openedExternalPages
        self.signOutCount = signOutCount
        self.deletedAccountCount = deletedAccountCount
    }

    @MainActor
    init(_ host: any SettingHosting) {
        let setting = host.setting
        let state = setting.state
        self.init(
            menuItems: setting.menuGroups.flatMap(\.items).map(SnapshotName.settingMenuItem),
            unreadInquiryCount: setting.unreadInquiryCount,
            path: state.path.map(SnapshotName.settingDestination),
            fullScreen: state.fullScreen.map { "\($0)" },
            alert: state.alert.map { "\($0)" },
            sharingInvitation: state.sharingInvitation?.token,
            isPresentedAccountLink: state.isPresentedAccountLink,
            isPresentedProfileSetting: setting.profileSetting != nil,
            isProcessing: state.isProcessing,
            error: state.error.map(SnapshotName.error),
            isDismissed: state.isDismissed,
            openedExternalPages: host.openedExternalPages.map { "\($0)" },
            signOutCount: host.signOutCount,
            deletedAccountCount: host.deletedAccountCount
        )
    }

}

/// 設定画面の「通知設定」
public struct SettingNotificationSnapshot: Codable, Equatable, Sendable {

    /// 通知が許可されているときの設定
    public struct Reminder: Codable, Equatable, Sendable {

        public var isEnabled: Bool
        /// ふりかえり通知の時刻（`HH:mm`）
        public var time: String
        public var isAnnouncementNotificationEnabled: Bool
        /// Live Activityの項目を出すか（日本時間で、対応している端末）
        public var isLiveActivityAvailable: Bool
        public var isLiveActivityEnabled: Bool
        /// 設定アプリでLive Activityが許可されているか
        public var areActivitiesEnabled: Bool

        public init(
            isEnabled: Bool,
            time: String,
            isAnnouncementNotificationEnabled: Bool,
            isLiveActivityAvailable: Bool,
            isLiveActivityEnabled: Bool,
            areActivitiesEnabled: Bool
        ) {
            self.isEnabled = isEnabled
            self.time = time
            self.isAnnouncementNotificationEnabled = isAnnouncementNotificationEnabled
            self.isLiveActivityAvailable = isLiveActivityAvailable
            self.isLiveActivityEnabled = isLiveActivityEnabled
            self.areActivitiesEnabled = areActivitiesEnabled
        }

        @MainActor
        init(_ reminder: DailyCompletionReminderSettingViewModel) {
            let state = reminder.state
            self.init(
                isEnabled: state.setting.isEnabled,
                time: String(format: "%02d:%02d", state.setting.hour, state.setting.minute),
                isAnnouncementNotificationEnabled: state.isAnnouncementNotificationEnabled,
                isLiveActivityAvailable: state.liveActivityState.isAvailable,
                isLiveActivityEnabled: state.liveActivityState.isEnabled,
                areActivitiesEnabled: state.liveActivityState.areActivitiesEnabled
            )
        }

    }

    /// 通知が許可されているか。確かめ終わるまでは`nil`
    public var isAuthorized: Bool?
    /// 前の画面へ戻ったか
    public var isDismissed: Bool
    /// 通知が許可されていなければ`nil`
    public var reminder: Reminder?
    public var openedNotificationSettingsCount: Int
    public var openedSystemSettingsCount: Int

    public init(
        isAuthorized: Bool?,
        isDismissed: Bool = false,
        reminder: Reminder? = nil,
        openedNotificationSettingsCount: Int = 0,
        openedSystemSettingsCount: Int = 0
    ) {
        self.isAuthorized = isAuthorized
        self.isDismissed = isDismissed
        self.reminder = reminder
        self.openedNotificationSettingsCount = openedNotificationSettingsCount
        self.openedSystemSettingsCount = openedSystemSettingsCount
    }

    @MainActor
    init(_ host: any SettingNotificationHosting) {
        let notification = host.notification
        self.init(
            isAuthorized: notification.state.isAuthorized,
            isDismissed: notification.state.isDismissed,
            reminder: notification.reminder.map(Reminder.init),
            openedNotificationSettingsCount: host.openedNotificationSettingsCount,
            openedSystemSettingsCount: host.openedSystemSettingsCount
        )
    }

}

extension SnapshotName {

    static func settingMenuItem(_ item: SettingMenuItem) -> String {
        "\(item)"
    }

    static func settingMenuItem(named name: String) -> SettingMenuItem? {
        SettingMenuItem.allCases.first { settingMenuItem($0) == name }
    }

    static func settingDestination(_ destination: SettingDestination) -> String {
        switch destination {
        case let .inquiryDetail(inquiryId):
            "inquiryDetail:\(inquiryId)"

        case let .licenseDetail(licenseId):
            "licenseDetail:\(licenseId)"

        default:
            "\(destination)"
        }
    }

}
