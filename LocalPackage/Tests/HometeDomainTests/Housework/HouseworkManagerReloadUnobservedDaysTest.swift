//
//  HouseworkManagerReloadUnobservedDaysTest.swift
//  hometeTests
//

import Foundation
@testable import HometeDomain
import Testing

@MainActor
struct HouseworkManagerReloadUnobservedDaysTest {

    private let calendar = Calendar.japanese

    @Test("リスナーの期間より前の日は、その日の家事を取り直して手元へ反映する")
    func reloadsDayOutsideListenerPeriod() async {
        // Arrange

        let now = Date.now
        let pastDate = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -30, to: now) ?? now)
        let currentItem = HouseworkItem.makeForTest(id: 1, indexedDate: pastDate, state: .incomplete)
        let writtenItem = HouseworkItem.makeForTest(id: 1, indexedDate: pastDate, state: .completed)
        let fetchedRanges = TestBox<[ClosedRange<Date>]>(value: [])
        let manager = HouseworkManager(
            houseworkClient: .init(fetchItemsHandler: { _, start, end in
                fetchedRanges.value.append(start ... end)
                return [writtenItem]
            }),
            allItems: [currentItem],
            fetchedRange: pastDate ... now
        )

        // Act

        await manager.reloadUnobservedDays([pastDate], cohabitantId: "cohabitantId", calendar: calendar)

        // Assert

        let actual = await ReloadResult(fetchedRanges: fetchedRanges.value, allItems: manager.allItems)
        #expect(actual == ReloadResult(fetchedRanges: [pastDate ... pastDate], allItems: [writtenItem]))
    }

    @Test("リスナーで届く期間の日は取り直さない")
    func skipsDayInsideListenerPeriod() async {
        // Arrange

        let now = Date.now
        let today = calendar.startOfDay(for: now)
        let manager = HouseworkManager(
            houseworkClient: .init(fetchItemsHandler: { _, _, _ in
                Issue.record("取り直さない")
                return []
            }),
            allItems: [],
            fetchedRange: today ... now
        )

        // Act

        await manager.reloadUnobservedDays([today], cohabitantId: "cohabitantId", calendar: calendar)
    }

    @Test("初回フェッチを終えていなければ取り直さない")
    func skipsBeforeInitialFetch() async {
        // Arrange

        let now = Date.now
        let pastDate = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -30, to: now) ?? now)
        let manager = HouseworkManager(houseworkClient: .init(fetchItemsHandler: { _, _, _ in
            Issue.record("取り直さない")
            return []
        }))

        // Act

        await manager.reloadUnobservedDays([pastDate], cohabitantId: "cohabitantId", calendar: calendar)
    }

}

private struct ReloadResult: Equatable {

    let fetchedRanges: [ClosedRange<Date>]
    let allItems: [HouseworkItem]

}
