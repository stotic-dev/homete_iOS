//
//  ThanksReminderDayTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

struct ThanksReminderDayTest {

    @Test("端末のタイムゾーンに関係なく、日本時間の日付にする", arguments: [
        // 2026-11-28 14:59:59 UTC = 日本時間 23:59:59
        (1_795_877_999.0, "2026-11-28"),
        // 2026-11-28 15:00:00 UTC = 日本時間 翌0:00
        (1_795_878_000.0, "2026-11-29"),
    ])
    func initContaining_returnsJapanDay(timestamp: TimeInterval, expected: String) {
        // Act

        let actual = ThanksReminderDay(containing: Date(timeIntervalSince1970: timestamp))

        // Assert

        #expect(actual.value == expected)
    }

    @Test("yyyy-MM-ddの文字列から作れる")
    func initValue_validString_returnsDay() throws {
        // Act

        let actual = try #require(ThanksReminderDay(value: "2026-11-28"))

        // Assert

        #expect(actual == ThanksReminderDay(containing: Date(timeIntervalSince1970: 1_795_867_200)))
    }

    @Test("形が違う・存在しない日付の文字列からは作らない", arguments: [
        "",
        "2026/11/28",
        "2026-11-2",
        "2026-02-30",
        "20261128",
        "abcd-ef-gh",
    ])
    func initValue_invalidString_returnsNil(value: String) {
        // Act

        let actual = ThanksReminderDay(value: value)

        // Assert

        #expect(actual == nil)
    }

    @Test("終わる時刻は、日本時間の翌日0:00")
    func endDate_returnsNextMidnightInJapan() throws {
        // Arrange

        let sut = try #require(ThanksReminderDay(value: "2026-11-28"))

        // Act

        let actual = sut.endDate

        // Assert

        // 2026-11-29 0:00 JST = 2026-11-28 15:00:00 UTC
        #expect(actual == Date(timeIntervalSince1970: 1_795_878_000))
    }

    @Test("月末の日が終わる時刻は、翌月1日の0:00")
    func endDate_lastDayOfMonth_returnsFirstDayOfNextMonth() throws {
        // Arrange

        let sut = try #require(ThanksReminderDay(value: "2026-12-31"))

        // Act

        let actual = sut.endDate

        // Assert

        // 2027-01-01 0:00 JST = 2026-12-31 15:00:00 UTC
        #expect(actual == Date(timeIntervalSince1970: 1_798_729_200))
    }

}
