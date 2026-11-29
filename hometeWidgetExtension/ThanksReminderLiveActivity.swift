//
//  ThanksReminderLiveActivity.swift
//  hometeWidgetExtension
//

import ActivityKit
import HometeDomain
import HometeLiveActivity
import SwiftUI
import ThanksLiveActivityFeatureUI
import WidgetKit

/// ありがとうを促すLive Activity（doc/adr/0073）
///
/// 開始と終了はサーバーがpush-to-startで行うため、ここでは見た目を並べるだけにする。
/// 見た目は`ThanksLiveActivityFeatureUI`に置き、VRTで確かめる。
/// タップすると、ありがとうを伝えられる今日の家事の一覧を開く。
struct ThanksReminderLiveActivity: Widget {

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ThanksReminderAttributes.self) { _ in
            ThanksReminderLockScreenView()
                .activityBackgroundTint(ThanksReminderLockScreenView.backgroundColor)
                .activitySystemActionForegroundColor(ThanksReminderLockScreenView.systemActionForegroundColor)
                .widgetURL(ThanksLiveActivityLink.url)
        } dynamicIsland: { _ in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    ThanksReminderIslandExpandedView()
                }
            } compactLeading: {
                ThanksReminderIslandIconView()
            } compactTrailing: {
                ThanksReminderIslandCompactTrailingView()
            } minimal: {
                ThanksReminderIslandIconView()
            }
            .widgetURL(ThanksLiveActivityLink.url)
        }
    }

}
