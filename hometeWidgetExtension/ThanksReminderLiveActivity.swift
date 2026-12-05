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
        ActivityConfiguration(for: ThanksReminderAttributes.self) { context in
            ThanksReminderLockScreenView(progress: context.state.progress) {
                countdown(for: context.attributes)
            }
            .activityBackgroundTint(ThanksReminderStyle.backgroundColor)
            .activitySystemActionForegroundColor(ThanksReminderStyle.systemActionForegroundColor)
            .widgetURL(ThanksLiveActivityLink.url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    ThanksReminderIslandExpandedView(progress: context.state.progress) {
                        countdown(for: context.attributes)
                    }
                }
            } compactLeading: {
                ThanksReminderIslandIconView()
            } compactTrailing: {
                ThanksReminderIslandCompactTrailingView(progress: context.state.progress)
            } minimal: {
                ThanksReminderIslandIconView()
            }
            .widgetURL(ThanksLiveActivityLink.url)
        }
    }

}

private extension ThanksReminderLiveActivity {

    /// 今日（日本時間）が終わるまでのカウントダウン
    /// - Note: `Text(timerInterval:)`はOSが1秒ごとに描き直すため、サーバーから更新を送らなくても進む。
    ///         0:00を過ぎると0:00のまま止まる（0:00にサーバーが終了させる）
    func countdown(for attributes: ThanksReminderAttributes) -> Text {
        let now = Date.now
        let endDate = ThanksReminderDay(value: attributes.day)?.endDate ?? now
        return Text(timerInterval: now ... max(now, endDate), countsDown: true)
    }

}
