//
//  AppIntrospector+Setting.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 設定画面（メニュー）と、通知設定の操作
extension AppIntrospector {

    static let settingActionNames: Set<String> = [
        "tapMenu", "openProfile", "linkAccount", "logout", "deleteAccount", "close",
        "confirmLogout", "confirmDeleteAccount", "manageSubscription", "cancel",
        "back", "selectLicense", "completeShare", "cancelShare",
        "enableNotification", "skip", "setReminderEnabled", "setReminderTime",
        "setLiveActivityEnabled", "openSystemSettings", "setAnnouncementEnabled",
    ]

    func settingSnapshot(_ root: AgentSession.SettingRoot, actions: [ActionDescriptor]) -> AppSnapshot {
        switch root {
        case let .menu(host):
            AppSnapshot(currentScreen: currentScreen, availableActions: actions, setting: SettingSnapshot(host))

        case let .notification(host):
            AppSnapshot(
                currentScreen: currentScreen,
                availableActions: actions,
                settingNotification: SettingNotificationSnapshot(host)
            )

        case let .debugMenu(host):
            AppSnapshot(currentScreen: currentScreen, availableActions: actions, debugMenu: DebugMenuSnapshot(host))
        }
    }

    func settingScreen(_ root: AgentSession.SettingRoot) -> ScreenName {
        switch root {
        case let .menu(host):
            let setting = host.setting
            let state = setting.state
            if state.sharingInvitation != nil || state.isPresentedAccountLink || setting.profileSetting != nil {
                return .settingSheet
            }
            if state.fullScreen != nil {
                return .settingFullScreen
            }
            return state.path.isEmpty ? .setting : .settingPushed

        case let .notification(host):
            return host.notification.state.isAuthorized == false ? .settingNotificationGuide : .settingNotification

        case let .debugMenu(host):
            return debugMenuScreen(host)
        }
    }

    func settingActions(_ root: AgentSession.SettingRoot) -> [AvailableAction] {
        switch root {
        case let .menu(host):
            settingMenuActions(host.setting)

        case let .notification(host):
            settingNotificationActions(host.notification)

        case let .debugMenu(host):
            debugMenuActions(host)
        }
    }

}

// MARK: - メニュー

private extension AppIntrospector {

    func settingMenuActions(_ setting: SettingViewModel) -> [AvailableAction] {
        let state = setting.state
        // 招待の発行・ログアウト・退会の途中は、全画面の通信中の表示で何も押せない。閉じた後も何も押せない
        if state.isProcessing || state.isDismissed {
            return []
        }
        if let sheetActions = settingSheetActions(setting) {
            return sheetActions
        }
        if state.fullScreen != nil {
            return [AvailableAction("close", summary: "全画面で出した画面を閉じる") { _ in setting.send(.fullScreenDismissed) }]
        }
        if !state.path.isEmpty {
            return settingPushedActions(setting)
        }
        if state.error != nil {
            return [AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in setting.send(.errorDismissed) }]
        }
        if let alert = state.alert {
            return settingAlertActions(alert, setting: setting)
        }
        return settingMenuRootActions(setting)
    }

    func settingMenuRootActions(_ setting: SettingViewModel) -> [AvailableAction] {
        let items = setting.menuGroups.flatMap(\.items)
        let names = items.map(SnapshotName.settingMenuItem)
        var actions = [
            AvailableAction(
                "tapMenu",
                summary: "メニューの項目を押す（item は setting.menuItems のどれか）",
                arguments: ["item"]
            ) { arguments throws(IntrospectionError) in
                let name = arguments["item", default: ""]
                guard let item = SnapshotName.settingMenuItem(named: name), items.contains(item) else {
                    throw IntrospectionError(code: .invalidArguments, message: "item は \(names) のどれかです")
                }
                setting.send(.menuItemTapped(item))
            },
            AvailableAction("openProfile", summary: "プロフィールの行を押す（プロフィール設定のシートを出す）") { _ in
                setting.send(.profileTapped)
            },
        ]
        if setting.context.isAnonymous {
            actions.append(AvailableAction("linkAccount", summary: "「Appleアカウントと連携」を押す") { _ in
                setting.send(.accountLinkTapped)
            })
        }
        actions += [
            AvailableAction("logout", summary: "「ログアウト」を押す（確認のアラートを出す）") { _ in
                setting.send(.logoutTapped)
            },
            AvailableAction("deleteAccount", summary: "「退会」を押す（確認のアラートを出す）") { _ in
                setting.send(.accountDeletionTapped)
            },
            AvailableAction("close", summary: "閉じるボタンを押す") { _ in
                setting.send(.closeTapped)
            },
        ]
        return actions
    }

    func settingAlertActions(_ alert: SettingViewModel.Alert, setting: SettingViewModel) -> [AvailableAction] {
        let cancel = AvailableAction("cancel", summary: "確認のアラートで「キャンセル」を押す") { _ in
            setting.send(.alertDismissed)
        }
        switch alert {
        case .logoutConfirm:
            return [
                AvailableAction("confirmLogout", summary: "確認のアラートで「ログアウト」を押す") { _ in
                    setting.send(.logoutConfirmed)
                },
                cancel,
            ]

        case .accountDeletionConfirm:
            var actions = [
                AvailableAction("confirmDeleteAccount", summary: "確認のアラートで「退会する」を押す") { _ in
                    setting.send(.accountDeletionConfirmed)
                },
            ]
            // 自動更新中だけ、退会だけでは課金が止まらないため解約手続きへの導線を出す
            if setting.context.plan.willAutoRenew {
                actions.append(AvailableAction("manageSubscription", summary: "確認のアラートで「解約手続きへ」を押す") { _ in
                    setting.send(.manageSubscriptionInDeletionTapped)
                })
            }
            return actions + [cancel]
        }
    }

    /// pushで開いた画面の操作。中身は設定画面のViewModelが持たないので、戻ることと、ライセンスの一覧から詳細を開くことだけ
    func settingPushedActions(_ setting: SettingViewModel) -> [AvailableAction] {
        let path = setting.state.path
        var actions = [
            AvailableAction("back", summary: "戻るボタンを押す（一番上の画面を閉じる）") { _ in
                setting.send(.pathChanged(Array(path.dropLast())))
            },
        ]
        if path.last == .licenseList {
            actions.append(AvailableAction(
                "selectLicense",
                summary: "ライセンスの一覧で項目を押す（id はライセンスのID）",
                arguments: ["id"]
            ) { arguments in
                setting.send(.licenseTapped(id: arguments["id", default: ""]))
            })
        }
        return actions
    }

    // swiftlint:disable discouraged_optional_collection
    /// 共有・Apple連携・プロフィール設定のシートを出している間の操作。出していなければ`nil`
    func settingSheetActions(_ setting: SettingViewModel) -> [AvailableAction]? {
        let state = setting.state
        if let invitation = state.sharingInvitation {
            // 共有シートは、閉じた後に共有の結果が届く
            return [
                AvailableAction("completeShare", summary: "共有シートで招待を送る") { _ in
                    setting.send(.shareDismissed)
                    setting.send(.shareFinished(invitation, isCompleted: true))
                },
                AvailableAction("cancelShare", summary: "共有シートを閉じる（送らない）") { _ in
                    setting.send(.shareDismissed)
                    setting.send(.shareFinished(invitation, isCompleted: false))
                },
            ]
        }
        if state.isPresentedAccountLink {
            return [AvailableAction("dismiss", summary: "Apple連携のシートを閉じる") { _ in
                setting.send(.accountLinkDismissed)
            }]
        }
        if setting.profileSetting != nil {
            // シートの中身はプロフィール設定のシナリオ（profile）で動かす。開いた直後は変更が無いので、スワイプで閉じられる
            return [AvailableAction("dismiss", summary: "プロフィール設定のシートを下へスワイプして閉じる") { _ in
                setting.send(.profileSettingDismissed)
            }]
        }
        return nil
    }
    // swiftlint:enable discouraged_optional_collection

}

// MARK: - 通知設定

private extension AppIntrospector {

    func settingNotificationActions(_ notification: SettingNotificationViewModel) -> [AvailableAction] {
        let state = notification.state
        guard !state.isDismissed else { return [] }
        switch state.isAuthorized {
        case .none:
            // 権限を確かめている間は何も出さない
            return []

        case .some(false):
            return [
                AvailableAction("enableNotification", summary: "「通知をオンにする」を押す") { _ in
                    notification.send(.enableNotificationTapped)
                },
                AvailableAction("skip", summary: "「あとで」を押す（前の画面へ戻る）") { _ in
                    notification.send(.skipTapped)
                },
            ]

        case .some(true):
            return notification.reminder.map(reminderActions) ?? []
        }
    }

    func reminderActions(_ reminder: DailyCompletionReminderSettingViewModel) -> [AvailableAction] {
        let state = reminder.state
        var actions = [
            AvailableAction(
                "setReminderEnabled",
                summary: "ふりかえり通知のオン・オフを切り替える（isEnabled は true・false）",
                arguments: ["isEnabled"]
            ) { arguments throws(IntrospectionError) in
                try reminder.send(.enabledChanged(Self.bool(arguments, "isEnabled")))
            },
        ]
        // 時刻は、ふりかえり通知がオンのときだけ選べる
        if state.setting.isEnabled {
            actions.append(AvailableAction(
                "setReminderTime",
                summary: "ふりかえり通知の時刻を選ぶ（time は HH:mm）",
                arguments: ["time"]
            ) { arguments throws(IntrospectionError) in
                let (hour, minute) = try Self.time(arguments)
                reminder.send(.timeChanged(hour: hour, minute: minute))
            })
        }
        if state.liveActivityState.isAvailable {
            actions.append(AvailableAction(
                "setLiveActivityEnabled",
                summary: "Live Activityのオン・オフを切り替える（isEnabled は true・false）",
                arguments: ["isEnabled"]
            ) { arguments throws(IntrospectionError) in
                try reminder.send(.liveActivityEnabledChanged(Self.bool(arguments, "isEnabled")))
            })
            if state.liveActivityState.needsSystemPermission {
                actions.append(AvailableAction("openSystemSettings", summary: "Live Activityの案内で「設定を開く」を押す") { _ in
                    reminder.send(.openSystemSettingsTapped)
                })
            }
        }
        actions.append(AvailableAction(
            "setAnnouncementEnabled",
            summary: "お知らせの通知のオン・オフを切り替える（isEnabled は true・false）",
            arguments: ["isEnabled"]
        ) { arguments throws(IntrospectionError) in
            try reminder.send(.announcementNotificationEnabledChanged(Self.bool(arguments, "isEnabled")))
        })
        return actions
    }

    static func bool(_ arguments: [String: String], _ key: String) throws(IntrospectionError) -> Bool {
        switch arguments[key] {
        case "true":
            return true

        case "false":
            return false

        default:
            throw IntrospectionError(code: .invalidArguments, message: "\(key) は true・false のどちらかです")
        }
    }

    /// `HH:mm`（時・分とも2桁の数字）を読む。空の要素・数字でない要素・範囲の外は、読み飛ばさずに誤りにする
    static func time(_ arguments: [String: String]) throws(IntrospectionError) -> (hour: Int, minute: Int) {
        let parts = arguments["time", default: ""].split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let hour = twoDigits(parts[0]), (0 ..< 24).contains(hour),
              let minute = twoDigits(parts[1]), (0 ..< 60).contains(minute)
        else {
            throw IntrospectionError(code: .invalidArguments, message: "time は HH:mm（00:00〜23:59）です")
        }
        return (hour, minute)
    }

    static func twoDigits(_ text: Substring) -> Int? {
        guard text.count == 2, text.allSatisfy(\.isASCII), text.allSatisfy(\.isNumber) else { return nil }
        return Int(text)
    }

}

@MainActor
public extension AgentSession.Root {

    /// 設定画面（メニュー）・通知設定。開く元の代役は置かない
    static func setting(_ root: AgentSession.SettingRoot) -> Self {
        Self(
            screen: { $0.settingScreen(root) },
            snapshot: { $0.settingSnapshot(root, actions: $1) },
            actions: { $0.settingActions(root) }
        )
    }

}
