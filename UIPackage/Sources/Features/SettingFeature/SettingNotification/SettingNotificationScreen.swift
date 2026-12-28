//
//  SettingNotificationScreen.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SettingFeatureUI
import SwiftUI

/// 設定画面の「通知設定」から開く画面
///
/// 状態と判断は`SettingNotificationViewModel`にあり（doc/adr/0072）。
/// 通知が許可されている場合は、毎日のふりかえり通知の設定を表示する。
/// 許可されていない場合は、これまで通り通知の権限を案内する。
struct SettingNotificationScreen: View {

    @Environment(\.scenePhase) var scenePhase
    @Environment(\.dismiss) var dismiss

    @State var viewModel: SettingNotificationViewModel

    static func make() -> some View {
        SettingNotificationScreenLoader()
    }

    var body: some View {
        content
            .task {
                viewModel.send(.appeared)
            }
            .onChange(of: scenePhase) { _, newPhase in
                // 案内から設定アプリで通知を許可して戻ってきた場合に、設定内容の表示へ切り替える
                guard newPhase == .active else { return }
                viewModel.send(.becameActive)
            }
            .onChange(of: viewModel.state.isDismissed) { _, isDismissed in
                if isDismissed {
                    dismiss()
                }
            }
    }

}

// MARK: - UI定義

private extension SettingNotificationScreen {

    @ViewBuilder
    var content: some View {
        switch viewModel.state.isAuthorized {
        case .none:
            // 権限の確認は一瞬で終わるため、ローディング表示は出さずに空けておく
            Color.clear

        case .some(true):
            if let reminder = viewModel.reminder {
                DailyCompletionReminderSettingScreen(viewModel: reminder)
            }

        case .some(false):
            SettingNotificationPermissionGuideScreen(viewModel: viewModel)
        }
    }

}

/// 環境の値から`SettingNotificationViewModel`を作って、`SettingNotificationScreen`に渡す
private struct SettingNotificationScreenLoader: View {

    @Environment(\.calendar) var calendar
    @Environment(\.openURL) var openURL
    @Environment(\.appDependencies) var appDependencies

    var body: some View {
        SettingNotificationScreen(viewModel: .init(
            notificationPermissionClient: appDependencies.notificationPermissionClient,
            analyticsClient: appDependencies.analyticsClient,
            openNotificationSettings: { open(Self.notificationSettingsURLString) },
            makeReminder: makeReminder,
            tasks: TaskTracker()
        ))
    }

    func makeReminder() -> DailyCompletionReminderSettingViewModel {
        .init(
            dailyCompletionReminderUseCase: appDependencies.dailyCompletionReminderUseCase,
            announcementTopicUseCase: appDependencies.announcementTopicUseCase,
            thanksLiveActivityUseCase: appDependencies.thanksLiveActivityUseCase,
            openSystemSettings: { open(Self.settingsURLString) },
            calendar: calendar,
            now: { .now },
            tasks: TaskTracker()
        )
    }

    func open(_ urlString: String?) {
        guard let urlString, let url = URL(string: urlString) else { return }
        openURL(url)
    }

    /// 設定アプリのこのアプリの通知の設定
    static var notificationSettingsURLString: String? {
        #if canImport(UIKit)
        UIApplication.openNotificationSettingsURLString
        #else
        nil
        #endif
    }

    /// 設定アプリのこのアプリの設定
    static var settingsURLString: String? {
        #if canImport(UIKit)
        UIApplication.openSettingsURLString
        #else
        nil
        #endif
    }

}
