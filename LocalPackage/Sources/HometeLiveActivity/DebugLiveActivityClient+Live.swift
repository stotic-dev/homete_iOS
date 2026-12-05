//
//  DebugLiveActivityClient+Live.swift
//  LocalPackage
//

#if DEBUG && os(iOS)
import ActivityKit
import Foundation
import HometeDomain

public extension DebugLiveActivityClient {

    static let liveValue = DebugLiveActivityClient(
        start: {
            let attributes = ThanksReminderAttributes(day: ThanksReminderDay(containing: .now).value)
            // サーバーからの更新は受けないので、pushTypeは指定しない。
            // 件数を数える処理はまだ無いため、プログレスリングの見た目を確かめられるよう、固定の件数で開始する
            _ = try Activity.request(
                attributes: attributes,
                content: .init(
                    state: .init(progress: .init(totalCount: 5, remainingCount: 3)),
                    staleDate: nil
                ),
                pushType: nil
            )
        },
        endAll: {
            for activity in Activity<ThanksReminderAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    )

}
#endif
