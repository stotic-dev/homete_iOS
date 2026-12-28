//
//  Scenario+Setting.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

/// 設定画面（メニュー）のシナリオの前提
public struct SettingSetup: Sendable {

    /// 匿名のまま（Appleアカウントと未連携）か
    let isAnonymous: Bool
    /// 自動更新中のプレミアムプランを契約しているか
    let isPremium: Bool
    /// 招待リンクの発行が失敗するか
    let invitationFails: Bool

    init(isAnonymous: Bool = false, isPremium: Bool = false, invitationFails: Bool = false) {
        self.isAnonymous = isAnonymous
        self.isPremium = isPremium
        self.invitationFails = invitationFails
    }

}

/// 設定画面のシナリオで、一番下に出す画面
public enum SettingScenarioRoot: Sendable {

    /// 設定画面（メニュー）
    case menu(SettingSetup)
    /// 設定画面の「通知設定」
    case notification(SettingNotificationSetup)
    /// 設定画面のデバッグメニュー
    case debugMenu(DebugMenuSetup)

}

/// 通知設定のシナリオの前提
public struct SettingNotificationSetup: Sendable {

    /// 通知の許可の状態
    public enum Permission: Sendable {

        /// 許可されている
        case authorized
        /// まだ決めていない。ダイアログで許可する
        case notDetermined
        /// 許可しなかった（ダイアログはもう出ない）
        case denied

    }

    let permission: Permission
    /// 設定アプリでLive Activityが許可されているか
    let areActivitiesEnabled: Bool

    init(permission: Permission, areActivitiesEnabled: Bool = true) {
        self.permission = permission
        self.areActivitiesEnabled = areActivitiesEnabled
    }

}

public extension Scenario {

    static let setting = Scenario(
        name: "setting",
        summary: "設定画面。グループに参加している無料プランのアカウント（Apple連携済み）。問い合わせは inquiries と同じで、未読が1件ある。開いた画面（push・全画面・シート）を上に重ねて動かせる",
        root: .setting(.menu(.init()))
    )

    static let settingAnonymous = Scenario(
        name: "setting-anonymous",
        summary: "settingと同じ。匿名のまま（Apple連携の行が出て、招待を送るとApple連携のシートを出す）",
        root: .setting(.menu(.init(isAnonymous: true)))
    )

    static let settingPremium = Scenario(
        name: "setting-premium",
        summary: "settingと同じ。自動更新中のプレミアムプランを契約している（退会の確認に解約手続きへの導線が出る）",
        root: .setting(.menu(.init(isPremium: true)))
    )

    static let settingInvitationFails = Scenario(
        name: "setting-invitation-fails",
        summary: "settingと同じ。招待リンクの発行が失敗する",
        root: .setting(.menu(.init(invitationFails: true)))
    )

    static let settingNotification = Scenario(
        name: "setting-notification",
        summary: "通知設定。通知が許可されていて、ふりかえり通知は21:00にオン。Live Activity・お知らせの通知もオン",
        root: .setting(.notification(.init(permission: .authorized)))
    )

    static let settingNotificationLiveActivityOff = Scenario(
        name: "setting-notification-live-activity-off",
        summary: "setting-notificationと同じ。設定アプリでLive Activityが許可されていない",
        root: .setting(.notification(.init(permission: .authorized, areActivitiesEnabled: false)))
    )

    static let settingNotificationNotDetermined = Scenario(
        name: "setting-notification-not-determined",
        summary: "通知設定。通知の許可をまだ決めていない（案内からダイアログで許可する）",
        root: .setting(.notification(.init(permission: .notDetermined)))
    )

    static let settingNotificationDenied = Scenario(
        name: "setting-notification-denied",
        summary: "通知設定。通知を許可しなかった（案内から設定アプリの通知の設定を開く）",
        root: .setting(.notification(.init(permission: .denied)))
    )

}

extension Scenario {

    @MainActor
    func makeSettingRoot(
        _ root: SettingScenarioRoot,
        profileBackend: FixtureProfileBackend,
        tasks: TaskTracker,
        lifetime: ScenarioLifetime
    ) -> AgentSession.Root {
        switch root {
        case let .menu(setup):
            makeSettingMenuRoot(setup, profileBackend: profileBackend, tasks: tasks, lifetime: lifetime)

        case let .notification(setup):
            makeSettingNotificationRoot(setup, tasks: tasks)

        case let .debugMenu(setup):
            makeDebugMenuRoot(setup, tasks: tasks)
        }
    }

    /// 設定画面を一番下に出し、そこから開く画面（push・全画面・シート）を上に重ねられるようにする（doc/adr/0086）
    @MainActor
    func makeSettingMenuRoot(
        _ setup: SettingSetup,
        profileBackend: FixtureProfileBackend,
        tasks: TaskTracker,
        lifetime: ScenarioLifetime
    ) -> AgentSession.Root {
        let host = FixtureSettingHost(
            setup: setup,
            scenario: self,
            profileBackend: profileBackend,
            tasks: tasks,
            lifetime: lifetime
        )
        host.setting.send(.appeared)
        return .setting(navigating: host)
    }

    @MainActor
    func makeSettingNotificationRoot(_ setup: SettingNotificationSetup, tasks: TaskTracker) -> AgentSession.Root {
        let host = FixtureSettingNotificationHost(
            storage: SettingNotificationStorage(setup),
            calendar: Self.calendar,
            now: Self.now,
            tasks: tasks
        )
        host.notification.send(.appeared)
        return .setting(.notification(host))
    }

}
