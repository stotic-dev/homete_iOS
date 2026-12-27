//
//  HouseworkItemRecordingThanksTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeModel
import Testing

struct HouseworkItemRecordingThanksTest {

    private let day = Date.previewDate(year: 2026, month: 1, day: 1)
    private let firstSentAt = Date.previewDate(year: 2026, month: 1, day: 1, hour: 8)
    private let now = Date.previewDate(year: 2026, month: 1, day: 1, hour: 9)

    @Test("完了済みで、担当者に送る人以外がいれば、送った日時とコメントを記録する")
    func recordsThanks() {
        // Arrange

        let item = HouseworkItem.makeForTest(id: "laundry", indexedDate: day, state: .completed, executorId: "partner")

        // Act

        let actual = item.recordingThanks(from: "own", comment: "助かったよ", at: now)

        // Assert

        let expected = HouseworkItem.makeForTest(
            id: "laundry",
            indexedDate: day,
            state: .completed,
            executorId: "partner",
            thanks: ["own": .init(comment: "助かったよ", sentAt: now)]
        )
        #expect(actual == expected)
    }

    @Test("送ったことがある家事にコメントを付けて送り直すと、コメントだけを変え、最初に送った日時は変えない")
    func resendWithComment_keepsSentAt() {
        // Arrange

        let item = HouseworkItem.makeForTest(
            id: "laundry",
            indexedDate: day,
            state: .completed,
            executorId: "partner",
            thanks: ["own": .init(comment: nil, sentAt: firstSentAt)]
        )

        // Act

        let actual = item.recordingThanks(from: "own", comment: "助かったよ", at: now)

        // Assert

        let expected = HouseworkItem.makeForTest(
            id: "laundry",
            indexedDate: day,
            state: .completed,
            executorId: "partner",
            thanks: ["own": .init(comment: "助かったよ", sentAt: firstSentAt)]
        )
        #expect(actual == expected)
    }

    @Test(
        "完了していない・担当者が送る人だけ・送った家事にコメントなしで送り直したときは、記録しない",
        arguments: [
            HouseworkItem.makeForTest(id: "laundry", state: .incomplete),
            .makeForTest(id: "laundry", state: .completed, executorId: "own"),
            .makeForTest(
                id: "laundry",
                state: .completed,
                executorId: "partner",
                thanks: ["own": .init(comment: nil, sentAt: .previewDate(year: 2026, month: 1, day: 1))]
            ),
        ]
    )
    func notRecorded(item: HouseworkItem) {
        // Act

        let actual = item.recordingThanks(from: "own", comment: nil, at: now)

        // Assert

        #expect(actual == nil)
    }

    @Test("お願いされていた家事に送っても、お願いの情報は変えずに残す")
    func requestedItem_keepsRequest() {
        // Arrange

        let request = HouseworkRequest(requesteeId: "partner", requesterId: "own", requestedAt: day)
        let item = HouseworkItem.makeForTest(
            id: "laundry",
            indexedDate: day,
            state: .completed,
            executorId: "partner",
            request: request
        )

        // Act

        let actual = item.recordingThanks(from: "own", comment: "助かったよ", at: now)

        // Assert

        let expected = HouseworkItem.makeForTest(
            id: "laundry",
            indexedDate: day,
            state: .completed,
            executorId: "partner",
            thanks: ["own": .init(comment: "助かったよ", sentAt: now)],
            request: request
        )
        #expect(actual == expected)
    }

}
