//
//  ThanksReminderDay.swift
//  LocalPackage
//

import Foundation

/// ありがとうを促すLive Activityを表示する日（日本時間）
///
/// サーバー（homete_backend）はpush-to-startの`attributes.day`に`yyyy-MM-dd`で入れる。
/// 表示は日本時間の21:00〜0:00に固定しているため、端末のタイムゾーンに関係なく日本時間で扱う。
public struct ThanksReminderDay: Equatable, Sendable {

    /// `yyyy-MM-dd`の形の日付
    public let value: String

    /// 指定した時刻が含まれる、日本時間の日
    public init(containing date: Date) {
        let components = Self.calendar.dateComponents([.year, .month, .day], from: date)
        value = String(
            format: "%04d-%02d-%02d",
            components.year ?? .zero,
            components.month ?? .zero,
            components.day ?? .zero
        )
    }

    /// `yyyy-MM-dd`の文字列から作る
    /// - Returns: 形が違う・存在しない日付の場合は`nil`
    public init?(value: String) {
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              let date = Self.calendar.date(from: DateComponents(year: year, month: month, day: day)),
              Self.calendar.dateComponents([.year, .month, .day], from: date)
              == DateComponents(year: year, month: month, day: day) else { return nil }
        self.value = value
    }

    /// この日が終わる時刻（日本時間の翌日0:00）
    /// - Note: Live Activityの「今日が終わるまで」のカウントダウンに使う
    public var endDate: Date {
        // 生成時に存在する日付だと確かめているため、計算に失敗することはない
        // swiftlint:disable force_unwrapping
        let components = DateComponents(year: year, month: month, day: day)
        let start = Self.calendar.date(from: components)!
        return Self.calendar.date(byAdding: .day, value: 1, to: start)!
        // swiftlint:enable force_unwrapping
    }

}

private extension ThanksReminderDay {

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        // 固定の識別子なので、取得に失敗することはない
        // swiftlint:disable:next force_unwrapping
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    var year: Int {
        Int(value.prefix(4)) ?? .zero
    }

    var month: Int {
        Int(value.dropFirst(5).prefix(2)) ?? .zero
    }

    var day: Int {
        Int(value.suffix(2)) ?? .zero
    }

}
