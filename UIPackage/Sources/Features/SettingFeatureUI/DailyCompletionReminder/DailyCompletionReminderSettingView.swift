//
//  DailyCompletionReminderSettingView.swift
//  LocalPackage
//

import HometeModel
import HometeUI
import SwiftUI

/// 通知が許可されているときの通知設定画面の表示
public struct DailyCompletionReminderSettingView: View {

    let setting: DailyCompletionReminderSetting
    let calendar: Calendar
    let onChangeEnabled: (Bool) -> Void
    let onChangeTime: (_ hour: Int, _ minute: Int) -> Void
    let liveActivityState: ThanksLiveActivitySettingState
    let onChangeLiveActivityEnabled: (Bool) -> Void
    let onTapOpenSystemSettings: () -> Void
    let isAnnouncementNotificationEnabled: Bool
    let onChangeAnnouncementNotificationEnabled: (Bool) -> Void

    public init(
        setting: DailyCompletionReminderSetting,
        calendar: Calendar,
        onChangeEnabled: @escaping (Bool) -> Void,
        onChangeTime: @escaping (_ hour: Int, _ minute: Int) -> Void,
        liveActivityState: ThanksLiveActivitySettingState,
        onChangeLiveActivityEnabled: @escaping (Bool) -> Void,
        onTapOpenSystemSettings: @escaping () -> Void,
        isAnnouncementNotificationEnabled: Bool,
        onChangeAnnouncementNotificationEnabled: @escaping (Bool) -> Void
    ) {
        self.setting = setting
        self.calendar = calendar
        self.onChangeEnabled = onChangeEnabled
        self.onChangeTime = onChangeTime
        self.liveActivityState = liveActivityState
        self.onChangeLiveActivityEnabled = onChangeLiveActivityEnabled
        self.onTapOpenSystemSettings = onTapOpenSystemSettings
        self.isAnnouncementNotificationEnabled = isAnnouncementNotificationEnabled
        self.onChangeAnnouncementNotificationEnabled = onChangeAnnouncementNotificationEnabled
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: .space24) {
                VStack(alignment: .leading, spacing: .space8) {
                    sectionHeader
                    settingCard
                    Text(
                        "今日完了した家事がある日に、決めた時刻にお知らせします。1日の終わりに、家事をふりかえって感謝を伝え合えます。",
                        bundle: #bundle
                    )
                    .font(with: .caption)
                    .foregroundStyle(.textSecondary)
                    .padding(.horizontal, .space16)
                    if setting.isEnabled, liveActivityState.suppressesDailyCompletionReminder {
                        Text(
                            "Live Activityを表示する日は、ふりかえりの通知は届きません。通知の時刻に関係なく、21:00からLive Activityでお知らせします。",
                            bundle: #bundle
                        )
                        .font(with: .caption)
                        .foregroundStyle(.textSecondary)
                        .padding(.horizontal, .space16)
                    }
                }
                if liveActivityState.isAvailable {
                    liveActivitySection
                }
                announcementSection
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.space16)
        }
        // 純正の設定アプリと同じく、セクションのカードと画面の背景の色を分けて境目を見せる
        .background(.backgroundScreen)
        .navigationTitle(.localized("通知設定"))
        .inlineNavigationBarTitleDisplayMode()
        .softTopScrollEdgeEffect()
    }

}

// MARK: - UI定義

private extension DailyCompletionReminderSettingView {

    var sectionHeader: some View {
        Text("毎日の家事のふりかえり", bundle: #bundle)
            .font(with: .boldCaption)
            .foregroundStyle(.textSecondary)
            .padding(.horizontal, .space16)
    }

    var settingCard: some View {
        VStack(spacing: .space8) {
            Toggle(isOn: enabledBinding) {
                Text("ふりかえりの通知を受け取る", bundle: #bundle)
                    .font(with: .body)
                    .foregroundStyle(.textPrimary)
            }
            if setting.isEnabled {
                Divider()
                DatePicker(selection: timeBinding, displayedComponents: .hourAndMinute) {
                    Text("毎日の通知時刻", bundle: #bundle)
                        .font(with: .body)
                        .foregroundStyle(.textPrimary)
                }
                // 時・分の変換に使うcalendarと表示のタイムゾーンを揃え、設定した時刻がずれて表示されないようにする
                .environment(\.calendar, calendar)
                .environment(\.timeZone, calendar.timeZone)
            }
        }
        .padding(.space16)
        .background(.backgroundCard)
        .cornerRadius(.radius20)
    }

    var liveActivitySection: some View {
        VStack(alignment: .leading, spacing: .space8) {
            Text("ありがとうのLive Activity", bundle: #bundle)
                .font(with: .boldCaption)
                .foregroundStyle(.textSecondary)
                .padding(.horizontal, .space16)
            Toggle(isOn: liveActivityEnabledBinding) {
                Text("Live Activityを表示する", bundle: #bundle)
                    .font(with: .body)
                    .foregroundStyle(.textPrimary)
            }
            .padding(.space16)
            .background(.backgroundCard)
            .cornerRadius(.radius20)
            Text(
                "同居人がやってくれた家事にありがとうを伝えていない日に、21:00から0:00までロック画面とDynamic Islandでお知らせします。",
                bundle: #bundle
            )
            .font(with: .caption)
            .foregroundStyle(.textSecondary)
            .padding(.horizontal, .space16)
            if liveActivityState.needsSystemPermission {
                systemPermissionGuide
            }
        }
    }

    var systemPermissionGuide: some View {
        VStack(alignment: .leading, spacing: .space8) {
            Text("iPhoneの設定でLive Activityがオフになっているため、表示されません。", bundle: #bundle)
                .font(with: .caption)
                .foregroundStyle(.textPrimary)
            Button {
                onTapOpenSystemSettings()
            } label: {
                Text("設定を開く", bundle: #bundle)
                    .font(with: .boldCaption)
            }
        }
        .padding(.horizontal, .space16)
    }

    var liveActivityEnabledBinding: Binding<Bool> {
        .init {
            liveActivityState.isEnabled
        } set: { isEnabled in
            onChangeLiveActivityEnabled(isEnabled)
        }
    }

    var announcementSection: some View {
        VStack(alignment: .leading, spacing: .space8) {
            Text("お知らせ", bundle: #bundle)
                .font(with: .boldCaption)
                .foregroundStyle(.textSecondary)
                .padding(.horizontal, .space16)
            Toggle(isOn: announcementEnabledBinding) {
                Text("運営からのお知らせを受け取る", bundle: #bundle)
                    .font(with: .body)
                    .foregroundStyle(.textPrimary)
            }
            .padding(.space16)
            .background(.backgroundCard)
            .cornerRadius(.radius20)
            Text("メンテナンスや新しい機能など、大事なお知らせを通知でお届けします。オフにしても、ダッシュボードのベルから読めます。", bundle: #bundle)
                .font(with: .caption)
                .foregroundStyle(.textSecondary)
                .padding(.horizontal, .space16)
        }
    }

    var announcementEnabledBinding: Binding<Bool> {
        .init {
            isAnnouncementNotificationEnabled
        } set: { isEnabled in
            onChangeAnnouncementNotificationEnabled(isEnabled)
        }
    }

    var enabledBinding: Binding<Bool> {
        .init {
            setting.isEnabled
        } set: { isEnabled in
            onChangeEnabled(isEnabled)
        }
    }

    /// DatePickerは日時で扱うため、設定の時・分を今日の日時に載せて受け渡す
    var timeBinding: Binding<Date> {
        .init {
            calendar.date(bySettingHour: setting.hour, minute: setting.minute, second: .zero, of: .now) ?? .now
        } set: { date in
            let components = calendar.dateComponents([.hour, .minute], from: date)
            onChangeTime(components.hour ?? setting.hour, components.minute ?? setting.minute)
        }
    }

}

#if DEBUG
#Preview("DailyCompletionReminderSettingView_無効") {
    NavigationStack {
        DailyCompletionReminderSettingView(
            setting: .init(isEnabled: false, hour: 21, minute: 0),
            calendar: .japanese,
            onChangeEnabled: { _ in },
            onChangeTime: { _, _ in },
            liveActivityState: .unavailable,
            onChangeLiveActivityEnabled: { _ in },
            onTapOpenSystemSettings: {},
            isAnnouncementNotificationEnabled: true,
            onChangeAnnouncementNotificationEnabled: { _ in }
        )
    }
}

#Preview("DailyCompletionReminderSettingView_有効") {
    NavigationStack {
        DailyCompletionReminderSettingView(
            setting: .init(isEnabled: true, hour: 21, minute: 30),
            calendar: .japanese,
            onChangeEnabled: { _ in },
            onChangeTime: { _, _ in },
            liveActivityState: .unavailable,
            onChangeLiveActivityEnabled: { _ in },
            onTapOpenSystemSettings: {},
            isAnnouncementNotificationEnabled: true,
            onChangeAnnouncementNotificationEnabled: { _ in }
        )
    }
}

#Preview("DailyCompletionReminderSettingView_お知らせオフ") {
    NavigationStack {
        DailyCompletionReminderSettingView(
            setting: .init(isEnabled: true, hour: 21, minute: 30),
            calendar: .japanese,
            onChangeEnabled: { _ in },
            onChangeTime: { _, _ in },
            liveActivityState: .unavailable,
            onChangeLiveActivityEnabled: { _ in },
            onTapOpenSystemSettings: {},
            isAnnouncementNotificationEnabled: false,
            onChangeAnnouncementNotificationEnabled: { _ in }
        )
    }
}

#Preview("DailyCompletionReminderSettingView_LiveActivityオン") {
    NavigationStack {
        DailyCompletionReminderSettingView(
            setting: .init(isEnabled: true, hour: 22, minute: 0),
            calendar: .japanese,
            onChangeEnabled: { _ in },
            onChangeTime: { _, _ in },
            liveActivityState: .init(isAvailable: true, isEnabled: true, areActivitiesEnabled: true),
            onChangeLiveActivityEnabled: { _ in },
            onTapOpenSystemSettings: {},
            isAnnouncementNotificationEnabled: true,
            onChangeAnnouncementNotificationEnabled: { _ in }
        )
    }
}

#Preview("DailyCompletionReminderSettingView_LiveActivityオフ") {
    NavigationStack {
        DailyCompletionReminderSettingView(
            setting: .init(isEnabled: true, hour: 22, minute: 0),
            calendar: .japanese,
            onChangeEnabled: { _ in },
            onChangeTime: { _, _ in },
            liveActivityState: .init(isAvailable: true, isEnabled: false, areActivitiesEnabled: true),
            onChangeLiveActivityEnabled: { _ in },
            onTapOpenSystemSettings: {},
            isAnnouncementNotificationEnabled: true,
            onChangeAnnouncementNotificationEnabled: { _ in }
        )
    }
}

#Preview("DailyCompletionReminderSettingView_LiveActivityがOSで不許可") {
    NavigationStack {
        DailyCompletionReminderSettingView(
            setting: .init(isEnabled: true, hour: 22, minute: 0),
            calendar: .japanese,
            onChangeEnabled: { _ in },
            onChangeTime: { _, _ in },
            liveActivityState: .init(isAvailable: true, isEnabled: true, areActivitiesEnabled: false),
            onChangeLiveActivityEnabled: { _ in },
            onTapOpenSystemSettings: {},
            isAnnouncementNotificationEnabled: true,
            onChangeAnnouncementNotificationEnabled: { _ in }
        )
    }
}
#endif
