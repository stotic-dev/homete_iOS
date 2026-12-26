//
//  SettingExpectations.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport

/// 設定画面を開き、問い合わせの未読の数を読み終えるまで待ったドライバー
@MainActor
func settledSettingDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
    let driver = try await BehaviorDriver(scenario)
    await driver.introspector.settle()
    return driver
}

/// 設定画面の行動テストで使う、期待する値
enum SettingExpectations {

    static let tapMenu = ActionDescriptor(
        name: "tapMenu",
        summary: "メニューの項目を押す（item は setting.menuItems のどれか）",
        arguments: ["item"]
    )
    static let openProfile = ActionDescriptor(
        name: "openProfile",
        summary: "プロフィールの行を押す（プロフィール設定のシートを出す）"
    )
    static let linkAccount = ActionDescriptor(name: "linkAccount", summary: "「Appleアカウントと連携」を押す")
    static let logout = ActionDescriptor(name: "logout", summary: "「ログアウト」を押す（確認のアラートを出す）")
    static let deleteAccount = ActionDescriptor(name: "deleteAccount", summary: "「退会」を押す（確認のアラートを出す）")
    static let close = ActionDescriptor(name: "close", summary: "閉じるボタンを押す")
    static let confirmLogout = ActionDescriptor(name: "confirmLogout", summary: "確認のアラートで「ログアウト」を押す")
    static let confirmDeleteAccount = ActionDescriptor(
        name: "confirmDeleteAccount",
        summary: "確認のアラートで「退会する」を押す"
    )
    static let manageSubscription = ActionDescriptor(
        name: "manageSubscription",
        summary: "確認のアラートで「解約手続きへ」を押す"
    )
    static let cancel = ActionDescriptor(name: "cancel", summary: "確認のアラートで「キャンセル」を押す")
    static let dismissError = ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる")
    static let back = ActionDescriptor(name: "back", summary: "戻るボタンを押す（一番上の画面を閉じる）")
    static let selectLicense = ActionDescriptor(
        name: "selectLicense",
        summary: "ライセンスの一覧で項目を押す（id はライセンスのID）",
        arguments: ["id"]
    )
    static let closeFullScreen = ActionDescriptor(name: "close", summary: "全画面で出した画面を閉じる")
    static let completeShare = ActionDescriptor(name: "completeShare", summary: "共有シートで招待を送る")
    static let cancelShare = ActionDescriptor(name: "cancelShare", summary: "共有シートを閉じる（送らない）")
    static let dismissAccountLink = ActionDescriptor(name: "dismiss", summary: "Apple連携のシートを閉じる")
    static let dismissProfile = ActionDescriptor(
        name: "dismiss",
        summary: "プロフィール設定のシートを下へスワイプして閉じる"
    )

    /// メニューの操作（Apple連携済み）
    static let menuActions = [tapMenu, openProfile, logout, deleteAccount, close]

    /// グループに参加しているときのメニューの項目（デバッグビルド）
    static let menuItems = [
        "memberInvitation", "taskTemplate", "frequentHousework", "notificationPermission", "premiumPlan",
        "inquiry", "termsOfService", "privacyPolicy", "license", "debugMenu",
    ]

    static func setting(
        path: [String] = [],
        fullScreen: String? = nil,
        alert: String? = nil,
        sharingInvitation: String? = nil,
        isPresentedAccountLink: Bool = false,
        isPresentedProfileSetting: Bool = false,
        error: String? = nil,
        isDismissed: Bool = false,
        openedExternalPages: [String] = [],
        signOutCount: Int = 0,
        deletedAccountCount: Int = 0
    ) -> SettingSnapshot {
        SettingSnapshot(
            menuItems: menuItems,
            unreadInquiryCount: 2,
            path: path,
            fullScreen: fullScreen,
            alert: alert,
            sharingInvitation: sharingInvitation,
            isPresentedAccountLink: isPresentedAccountLink,
            isPresentedProfileSetting: isPresentedProfileSetting,
            error: error,
            isDismissed: isDismissed,
            openedExternalPages: openedExternalPages,
            signOutCount: signOutCount,
            deletedAccountCount: deletedAccountCount
        )
    }

    static func settingScreen(
        _ screen: ScreenName = .setting,
        _ setting: SettingSnapshot = setting(),
        actions: [ActionDescriptor] = menuActions
    ) -> AppSnapshot {
        AppSnapshot(currentScreen: screen, availableActions: actions, setting: setting)
    }

    /// 設定画面（メニュー）を出している画面
    static func settingScreen(_ setting: SettingSnapshot, actions: [ActionDescriptor] = menuActions) -> AppSnapshot {
        settingScreen(.setting, setting, actions: actions)
    }

}

/// 通知設定の行動テストで使う、期待する値
enum SettingNotificationExpectations {

    static let enableNotification = ActionDescriptor(name: "enableNotification", summary: "「通知をオンにする」を押す")
    static let skip = ActionDescriptor(name: "skip", summary: "「あとで」を押す（前の画面へ戻る）")
    static let setReminderEnabled = ActionDescriptor(
        name: "setReminderEnabled",
        summary: "ふりかえり通知のオン・オフを切り替える（isEnabled は true・false）",
        arguments: ["isEnabled"]
    )
    static let setReminderTime = ActionDescriptor(
        name: "setReminderTime",
        summary: "ふりかえり通知の時刻を選ぶ（time は HH:mm）",
        arguments: ["time"]
    )
    static let setLiveActivityEnabled = ActionDescriptor(
        name: "setLiveActivityEnabled",
        summary: "Live Activityのオン・オフを切り替える（isEnabled は true・false）",
        arguments: ["isEnabled"]
    )
    static let openSystemSettings = ActionDescriptor(
        name: "openSystemSettings",
        summary: "Live Activityの案内で「設定を開く」を押す"
    )
    static let setAnnouncementEnabled = ActionDescriptor(
        name: "setAnnouncementEnabled",
        summary: "お知らせの通知のオン・オフを切り替える（isEnabled は true・false）",
        arguments: ["isEnabled"]
    )

    /// `setReminderTime`の時刻がHH:mmでないときのエラー
    static let invalidTimeError = IntrospectionError(code: .invalidArguments, message: "time は HH:mm（00:00〜23:59）です")

    static let guideActions = [enableNotification, skip]
    /// ふりかえり通知がオンで、Live Activityが許可されているときの操作
    static let reminderActions = [setReminderEnabled, setReminderTime, setLiveActivityEnabled, setAnnouncementEnabled]

    /// 通知が許可されていて、どれもオンの設定
    static func reminder(
        isEnabled: Bool = true,
        time: String = "21:00",
        isAnnouncementNotificationEnabled: Bool = true,
        isLiveActivityEnabled: Bool = true,
        areActivitiesEnabled: Bool = true
    ) -> SettingNotificationSnapshot.Reminder {
        .init(
            isEnabled: isEnabled,
            time: time,
            isAnnouncementNotificationEnabled: isAnnouncementNotificationEnabled,
            isLiveActivityAvailable: true,
            isLiveActivityEnabled: isLiveActivityEnabled,
            areActivitiesEnabled: areActivitiesEnabled
        )
    }

    static func notificationScreen(
        _ screen: ScreenName,
        _ notification: SettingNotificationSnapshot,
        actions: [ActionDescriptor]
    ) -> AppSnapshot {
        AppSnapshot(currentScreen: screen, availableActions: actions, settingNotification: notification)
    }

}
