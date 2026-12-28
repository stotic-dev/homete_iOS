//
//  SettingNotificationViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 設定画面の「通知設定」から開く画面の状態
///
/// UIからは`state`を読み、操作は`send(_:)`で送る（doc/adr/0072）。
/// 通知が許可されていれば、毎日のふりかえり通知などの設定（`reminder`）を出す。
/// 許可されていなければ通知の権限を案内し、ダイアログで許可されたらその場で設定に切り替える。
@MainActor
@Observable
public final class SettingNotificationViewModel {

    public struct State: Equatable, Sendable {

        /// 通知が許可されているか。確かめ終わるまでは`nil`
        public var isAuthorized: Bool?
        /// 前の画面へ戻るか（案内で「あとで」を押した・ダイアログで許可しなかった）
        public var isDismissed: Bool

        public init(isAuthorized: Bool? = nil, isDismissed: Bool = false) {
            self.isAuthorized = isAuthorized
            self.isDismissed = isDismissed
        }

    }

    public enum Action: Equatable, Sendable {

        /// 画面を開いた
        case appeared
        /// アプリが前面に戻った（設定アプリで通知を許可して戻ってきた場合に、設定の表示へ切り替える）
        case becameActive
        /// 案内で「通知をオンにする」を押した
        case enableNotificationTapped
        /// 案内で「あとで」を押した
        case skipTapped

    }

    enum Message {

        case action(Action)
        case authorizationChecked(Bool)
        case authorizationRequested(isDetermined: Bool, isGranted: Bool?)

    }

    public private(set) var state = State()
    /// 通知が許可されているときに出す、ふりかえり通知などの設定。許可されていなければ`nil`
    public private(set) var reminder: DailyCompletionReminderSettingViewModel?

    @ObservationIgnored private let notificationPermissionClient: NotificationPermissionClient
    @ObservationIgnored private let analyticsClient: AnalyticsClient
    @ObservationIgnored private let openNotificationSettings: @MainActor () -> Void
    @ObservationIgnored private let makeReminder: @MainActor () -> DailyCompletionReminderSettingViewModel
    @ObservationIgnored private let tasks: TaskTracker

    /// - Parameters:
    ///   - openNotificationSettings: 設定アプリの通知の設定を開く
    ///   - makeReminder: 通知が許可されているときに出す設定のViewModelを作る
    public init(
        notificationPermissionClient: NotificationPermissionClient,
        analyticsClient: AnalyticsClient,
        openNotificationSettings: @escaping @MainActor () -> Void,
        makeReminder: @escaping @MainActor () -> DailyCompletionReminderSettingViewModel,
        tasks: TaskTracker
    ) {
        self.notificationPermissionClient = notificationPermissionClient
        self.analyticsClient = analyticsClient
        self.openNotificationSettings = openNotificationSettings
        self.makeReminder = makeReminder
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

// MARK: - 状態の変更

private extension SettingNotificationViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .authorizationChecked(isAuthorized):
            applyAuthorization(isAuthorized)

        case let .authorizationRequested(isDetermined, isGranted):
            if isDetermined {
                // 権限の可否はすでに決まっているため、可否の結果は送らずに設定Appへの案内のみ行う
                analyticsClient.log(.notificationPermission(.permissionRequested(step: .setting, isGranted: nil)))
                openNotificationSettings()
                return
            }
            let isGranted = isGranted ?? false
            analyticsClient.log(.notificationPermission(.permissionRequested(step: .setting, isGranted: isGranted)))
            if isGranted {
                applyAuthorization(true)
            } else {
                state.isDismissed = true
            }
        }
    }

    func handle(_ action: Action) {
        switch action {
        case .appeared, .becameActive:
            checkAuthorization()

        case .enableNotificationTapped:
            requestAuthorization()

        case .skipTapped:
            analyticsClient.log(.notificationPermission(.skipped(step: .setting)))
            state.isDismissed = true
        }
    }

    func applyAuthorization(_ isAuthorized: Bool) {
        state.isAuthorized = isAuthorized
        if isAuthorized {
            // 開き直すたびに読み込み直さないよう、許可されている間は同じ設定の画面を使う
            if reminder == nil {
                reminder = makeReminder()
            }
        } else {
            reminder = nil
        }
    }

    func checkAuthorization() {
        tasks.run { [notificationPermissionClient] in
            let isAuthorized = await notificationPermissionClient.isAuthorized()
            self.update(.authorizationChecked(isAuthorized))
        }
    }

    func requestAuthorization() {
        tasks.run { [notificationPermissionClient] in
            if await notificationPermissionClient.isAuthorizationDetermined() {
                self.update(.authorizationRequested(isDetermined: true, isGranted: nil))
            } else {
                let isGranted = await notificationPermissionClient.requestAuthorization()
                self.update(.authorizationRequested(isDetermined: false, isGranted: isGranted))
            }
        }
    }

}
