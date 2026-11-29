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
            // サーバーからの更新は受けないので、pushTypeは指定しない
            _ = try Activity.request(
                attributes: attributes,
                content: .init(state: .init(), staleDate: nil),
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
