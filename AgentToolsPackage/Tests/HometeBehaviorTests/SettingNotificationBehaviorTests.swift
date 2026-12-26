//
//  SettingNotificationBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

private typealias Expected = SettingNotificationExpectations

/// 通知設定。通知の許可・設定アプリの境界はfixtureで、許可の状態をシナリオで決める
@MainActor
@Suite(.supported(by: .settingNotification))
struct SettingNotificationBehaviorTests {

    @Test("通知が許可されていれば、ふりかえり通知・Live Activity・お知らせの通知の設定を出す")
    func authorized() async throws {
        // Act

        let driver = try await settledSettingDriver(.settingNotification)

        // Assert

        #expect(driver.snapshot == Expected.notificationScreen(
            .settingNotification,
            .init(isAuthorized: true, reminder: Expected.reminder()),
            actions: Expected.reminderActions
        ))
    }

    @Test("ふりかえり通知をオフにすると、時刻を選ぶ操作を並べない")
    func disableReminder() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingNotification)

        // Act

        try await driver.performAndSettle("setReminderEnabled", ["isEnabled": "false"])

        // Assert

        #expect(driver.snapshot == Expected.notificationScreen(
            .settingNotification,
            .init(isAuthorized: true, reminder: Expected.reminder(isEnabled: false)),
            actions: [Expected.setReminderEnabled, Expected.setLiveActivityEnabled, Expected.setAnnouncementEnabled]
        ))
    }

    @Test("ふりかえり通知の時刻を選ぶと、その時刻にする")
    func changeTime() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingNotification)

        // Act

        try await driver.performAndSettle("setReminderTime", ["time": "07:30"])

        // Assert

        #expect(driver.snapshot == Expected.notificationScreen(
            .settingNotification,
            .init(isAuthorized: true, reminder: Expected.reminder(time: "07:30")),
            actions: Expected.reminderActions
        ))
    }

    @Test("時刻が範囲の外なら、引数の誤りを返す")
    func invalidTime() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingNotification)

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("setReminderTime", ["time": "25:00"])
        }

        // Assert

        #expect(error == Expected.invalidTimeError)
    }

    @Test(
        "時刻がHH:mmの形でなければ、引数の誤りを返し、時刻を変えない",
        arguments: ["07:oops:30", "07::30", "7:30", "07:3", "07:30:00", "0a:30", "", "07-30"]
    )
    func malformedTime(time: String) async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingNotification)

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("setReminderTime", ["time": time])
        }

        // Assert

        #expect(error == Expected.invalidTimeError)
        #expect(driver.snapshot == Expected.notificationScreen(
            .settingNotification,
            .init(isAuthorized: true, reminder: Expected.reminder()),
            actions: Expected.reminderActions
        ))
    }

    @Test("Live Activityをオフにすると、Live Activityの設定をオフにする")
    func disableLiveActivity() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingNotification)

        // Act

        try await driver.performAndSettle("setLiveActivityEnabled", ["isEnabled": "false"])

        // Assert

        #expect(driver.snapshot == Expected.notificationScreen(
            .settingNotification,
            .init(isAuthorized: true, reminder: Expected.reminder(isLiveActivityEnabled: false)),
            actions: Expected.reminderActions
        ))
    }

    @Test("お知らせの通知をオフにすると、お知らせの通知の設定をオフにする")
    func disableAnnouncement() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingNotification)

        // Act

        try await driver.performAndSettle("setAnnouncementEnabled", ["isEnabled": "false"])

        // Assert

        #expect(driver.snapshot == Expected.notificationScreen(
            .settingNotification,
            .init(isAuthorized: true, reminder: Expected.reminder(isAnnouncementNotificationEnabled: false)),
            actions: Expected.reminderActions
        ))
    }

    @Test("設定アプリでLive Activityが許可されていなければ、案内から設定アプリを開ける")
    func openSystemSettings() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingNotificationLiveActivityOff)

        // Act

        try driver.perform("openSystemSettings")

        // Assert

        #expect(driver.snapshot == Expected.notificationScreen(
            .settingNotification,
            .init(
                isAuthorized: true,
                reminder: Expected.reminder(areActivitiesEnabled: false),
                openedSystemSettingsCount: 1
            ),
            actions: [
                Expected.setReminderEnabled, Expected.setReminderTime, Expected.setLiveActivityEnabled,
                Expected.openSystemSettings, Expected.setAnnouncementEnabled,
            ]
        ))
    }

    @Test("通知の許可をまだ決めていなければ案内を出し、許可すると設定を出す")
    func requestAuthorization() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingNotificationNotDetermined)
        let guide = driver.snapshot

        // Act

        try await driver.performAndSettle("enableNotification")

        // Assert

        #expect(guide == Expected.notificationScreen(
            .settingNotificationGuide,
            .init(isAuthorized: false),
            actions: Expected.guideActions
        ))
        #expect(driver.snapshot == Expected.notificationScreen(
            .settingNotification,
            .init(isAuthorized: true, reminder: Expected.reminder()),
            actions: Expected.reminderActions
        ))
    }

    @Test("通知を許可しなかったなら、案内から設定アプリの通知の設定を開く")
    func openNotificationSettings() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingNotificationDenied)

        // Act

        try await driver.performAndSettle("enableNotification")

        // Assert

        #expect(driver.snapshot == Expected.notificationScreen(
            .settingNotificationGuide,
            .init(isAuthorized: false, openedNotificationSettingsCount: 1),
            actions: Expected.guideActions
        ))
    }

    @Test("案内で「あとで」を押すと前の画面へ戻り、何も押せなくなる")
    func skip() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingNotificationNotDetermined)

        // Act

        try driver.perform("skip")

        // Assert

        #expect(driver.snapshot == Expected.notificationScreen(
            .settingNotificationGuide,
            .init(isAuthorized: false, isDismissed: true),
            actions: []
        ))
    }

}
