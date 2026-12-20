//
//  ContributionAnalyticsExpectation.swift
//  LocalPackage
//

import Foundation
import HometeDomain

/// 分析画面のテストで期待する集計を、本番の集計（`ContributionAnalytics.make`）を通さずに組み立てる
struct ContributionAnalyticsExpectation {

    let calendar: Calendar
    let members: CohabitantMemberList

    /// 期待する集計を、本番の集計を通さずに組み立てる
    ///
    /// 週・月は`weekFrom`・`monthFrom`から基準日までを1日ずつ、年は`yearFrom`の月から12ヶ月を並べる。
    /// `achieved`（ユーザー → 日 → ポイント）の日だけに、ポイントと達成1件を入れる
    func make(
        period: DisplayPointPeriod,
        weekFrom: Date,
        monthFrom: Date,
        yearFrom: Date,
        achieved: [String: [Date: Int]] = [:]
    ) -> ContributionAnalytics {
        let through = calendar.startOfDay(for: period.anchor)
        let weekDays = days(from: weekFrom, through: through)
        let monthDays = days(from: monthFrom, through: through)
        let yearMonths = (0 ..< 12).compactMap { calendar.date(byAdding: .month, value: $0, to: yearFrom) }
        return .init(
            weekPointList: members.value.map { member in
                let days = pointsOfDays(weekDays, achieved: achieved[member.id] ?? [:])
                return .init(
                    userId: member.id,
                    userName: member.userName,
                    total: .init(value: days.reduce(0) { $0 + $1.point.value }),
                    totalAchievementCount: days.reduce(0) { $0 + $1.achievedCount },
                    elements: days,
                    startDate: weekFrom
                )
            },
            monthPointList: members.value.map { member in
                let days = pointsOfDays(monthDays, achieved: achieved[member.id] ?? [:])
                return .init(
                    userId: member.id,
                    userName: member.userName,
                    total: .init(value: days.reduce(0) { $0 + $1.point.value }),
                    totalAchievementCount: days.reduce(0) { $0 + $1.achievedCount },
                    elements: days,
                    startDate: monthFrom
                )
            },
            yearPointList: members.value.map { member in
                let months = pointsOfMonths(yearMonths, member: member, achieved: achieved[member.id] ?? [:])
                return .init(
                    userId: member.id,
                    userName: member.userName,
                    total: .init(value: months.reduce(0) { $0 + $1.total.value }),
                    totalAchievementCount: months.reduce(0) { $0 + $1.totalAchievementCount },
                    elements: months
                )
            },
            displayPeriod: period
        )
    }

    /// 2026/1/15を基準日にした集計（週は1/9〜、月は12/16〜、年は2025年2月〜）
    func onJanuary15(_ period: DisplayPointPeriod, achieved: [String: [Date: Int]] = [:]) -> ContributionAnalytics {
        make(
            period: period,
            weekFrom: .previewDate(year: 2026, month: 1, day: 9),
            monthFrom: .previewDate(year: 2025, month: 12, day: 16),
            yearFrom: .previewDate(year: 2025, month: 2, day: 1),
            achieved: achieved
        )
    }

    /// 2025/12/15を基準日にした集計（週は12/9〜、月は11/16〜、年は2025年1月〜）
    func onDecember15(_ period: DisplayPointPeriod, achieved: [String: [Date: Int]] = [:]) -> ContributionAnalytics {
        make(
            period: period,
            weekFrom: .previewDate(year: 2025, month: 12, day: 9),
            monthFrom: .previewDate(year: 2025, month: 11, day: 16),
            yearFrom: .previewDate(year: 2025, month: 1, day: 1),
            achieved: achieved
        )
    }

    private func days(from start: Date, through end: Date) -> [Date] {
        var days: [Date] = []
        var day = start
        while day <= end {
            days.append(day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return days
    }

    /// 日ごとの点。家事を達成していない日は0点・0件
    private func pointsOfDays(_ days: [Date], achieved: [Date: Int]) -> Set<PointOfDay> {
        Set(days.map { day in
            .init(indexedDay: day, point: .init(value: achieved[day] ?? 0), achievedCount: achieved[day] == nil ? 0 : 1)
        })
    }

    /// 月ごとの点。月の中身は家事を達成した日だけを持つ
    private func pointsOfMonths(
        _ months: [Date],
        member: CohabitantMember,
        achieved: [Date: Int]
    ) -> Set<PointOfMonth> {
        Set(months.map { month in
            let days = Set(achieved
                .filter { calendar.isDate($0.key, equalTo: month, toGranularity: .month) }
                .map { PointOfDay(indexedDay: $0.key, point: .init(value: $0.value)) })
            return .init(
                userId: member.id,
                userName: member.userName,
                total: .init(value: days.reduce(0) { $0 + $1.point.value }),
                totalAchievementCount: days.count,
                elements: days,
                startDate: month
            )
        })
    }

}
