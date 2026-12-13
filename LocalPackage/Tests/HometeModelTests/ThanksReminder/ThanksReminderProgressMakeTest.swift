//
//  ThanksReminderProgressMakeTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeModel
import Testing

struct ThanksReminderProgressMakeTest {

    @Test("今日の完了済みで担当者に自分以外が含まれる家事を分母に、まだ送っていないものを残りに数える")
    func make_countsTodayThankableItems() {
        // Arrange
        let today = Date.previewDate(year: 2026, month: 12, day: 5)
        let storedAllItems = StoredAllHouseworkList(value: [
            .makeForTest(items: [
                // 分母に入り、残りにも入る
                .makeForTest(id: 1, indexedDate: today, state: .completed, executorId: "partner"),
                // 分母に入るが、送ったので残りには入らない
                .makeForTest(
                    id: 2,
                    indexedDate: today,
                    state: .completed,
                    executorId: "partner",
                    thanks: ["own": .init(comment: nil, sentAt: .distantPast)]
                ),
                // 自分だけで終えた家事は数えない
                .makeForTest(id: 3, indexedDate: today, state: .completed, executorId: "own"),
                // 未完了は数えない
                .makeForTest(id: 4, indexedDate: today, state: .incomplete),
            ]),
            .makeForTest(items: [
                // 昨日の家事は数えない
                .makeForTest(
                    id: 5,
                    indexedDate: .previewDate(year: 2026, month: 12, day: 4),
                    state: .completed,
                    executorId: "partner"
                ),
            ]),
        ])

        // Act
        let actual = ThanksReminderProgress.make(
            storedAllItems: storedAllItems,
            ownUserId: "own",
            now: .previewDate(year: 2026, month: 12, day: 5, hour: 22),
            calendar: .japanese
        )

        // Assert
        #expect(actual == .init(totalCount: 2, remainingCount: 1))
    }

    @Test("ありがとうを伝えられる家事が無ければ、分母も残りも0にする")
    func make_noThankableItems_returnsZero() {
        // Arrange
        let storedAllItems = StoredAllHouseworkList(value: [])

        // Act
        let actual = ThanksReminderProgress.make(
            storedAllItems: storedAllItems,
            ownUserId: "own",
            now: .previewDate(year: 2026, month: 12, day: 5, hour: 22),
            calendar: .japanese
        )

        // Assert
        #expect(actual == .init(totalCount: 0, remainingCount: 0))
    }

}
