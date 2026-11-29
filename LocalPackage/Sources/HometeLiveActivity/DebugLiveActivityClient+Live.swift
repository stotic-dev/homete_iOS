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
            let attributes = ThanksReminderAttributes(day: japanDayString(of: .now))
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

private extension DebugLiveActivityClient {

    /// 日本時間の`yyyy-MM-dd`（サーバーが`attributes.day`に入れる形）
    static func japanDayString(of date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? .current
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? .zero,
            components.month ?? .zero,
            components.day ?? .zero
        )
    }

}
#endif
