//
//  DailyCompletionReminderRequest.swift
//  LocalPackage
//

import Foundation

/// OSへ予約するふりかえり通知1件分の内容
public struct DailyCompletionReminderRequest: Equatable, Sendable {

    /// 通知の識別子。同じ日の予約は同じ値になるため、何度予約しても1件に上書きされる
    public let identifier: String
    /// 通知を出す日時（年月日時分）
    public let fireDateComponents: DateComponents

    public init(identifier: String, fireDateComponents: DateComponents) {
        self.identifier = identifier
        self.fireDateComponents = fireDateComponents
    }

    /// 通知のタイトル
    public static let title: LocalizedStringResource = .localized("今日もおつかれさまでした")
    /// 通知の本文
    public static let body: LocalizedStringResource = .localized("今日終わった家事があります。ふりかえって、ありがとうを伝え合いませんか")

    /// 通知の本文
    /// - Parameter locale: 文面の言語。`nil`ならアプリが表示している言語
    public func body(locale: Locale? = nil) -> String {
        Self.body.resolved(locale: locale)
    }

}

public extension DailyCompletionReminderRequest {

    /// 指定した日のふりかえり通知の識別子
    static func identifier(for day: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: day)
        let year = components.year ?? .zero
        let month = components.month ?? .zero
        let dayOfMonth = components.day ?? .zero
        return "dailyCompletionReminder-\(year)-\(month)-\(dayOfMonth)"
    }

    /// 指定した日のふりかえり通知を組み立てる
    /// - Returns: 通知が無効な場合、または指定時刻をすでに過ぎている場合は`nil`
    static func make(
        day: Date,
        setting: DailyCompletionReminderSetting,
        now: Date,
        calendar: Calendar
    ) -> Self? {
        guard setting.isEnabled else { return nil }

        // Calendarが返すDateComponentsには`isLeapMonth`なども入るため、必要な値だけで組み直す
        let dayComponents = calendar.dateComponents([.year, .month, .day], from: day)
        let components = DateComponents(
            year: dayComponents.year,
            month: dayComponents.month,
            day: dayComponents.day,
            hour: setting.hour,
            minute: setting.minute
        )
        guard let fireDate = calendar.date(from: components),
              fireDate > now else { return nil }

        return .init(identifier: identifier(for: day, calendar: calendar), fireDateComponents: components)
    }

}
