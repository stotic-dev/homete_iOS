//
//  DailyCompletionReminderSettingScreen.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import SettingFeatureUI
import SwiftUI

/// 通知が許可されているときの通知設定画面
///
/// 状態と判断は`DailyCompletionReminderSettingViewModel`にあり（doc/adr/0072）、ここでは状態を読んで`send(_:)`するだけにする。
/// - Note: 通知の権限がある場合にだけ`SettingNotificationScreen`から表示される
struct DailyCompletionReminderSettingScreen: View {

    @Environment(\.calendar) var calendar
    @Environment(\.scenePhase) var scenePhase

    let viewModel: DailyCompletionReminderSettingViewModel

    var body: some View {
        DailyCompletionReminderSettingView(
            setting: viewModel.state.setting,
            calendar: calendar,
            onChangeEnabled: { viewModel.send(.enabledChanged($0)) },
            onChangeTime: { hour, minute in
                viewModel.send(.timeChanged(hour: hour, minute: minute))
            },
            liveActivityState: viewModel.state.liveActivityState,
            onChangeLiveActivityEnabled: { viewModel.send(.liveActivityEnabledChanged($0)) },
            onTapOpenSystemSettings: { viewModel.send(.openSystemSettingsTapped) },
            isAnnouncementNotificationEnabled: viewModel.state.isAnnouncementNotificationEnabled,
            onChangeAnnouncementNotificationEnabled: { viewModel.send(.announcementNotificationEnabledChanged($0)) }
        )
        .task {
            viewModel.send(.appeared)
        }
        // 設定アプリでLive Activityを許可して戻ってきたときに、案内を消す
        .onChange(of: scenePhase) {
            guard scenePhase == .active else { return }
            viewModel.send(.becameActive)
        }
        .trackScreenView(.settingNotification)
    }

}
