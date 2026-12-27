//
//  ReceivedRequestSummaryTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeModel
import Testing

struct ReceivedRequestSummaryTest {

    private let calendar = Calendar.japanese
    private let today = Date.previewDate(year: 2026, month: 10, day: 6)
    private let now = Date.previewDate(year: 2026, month: 10, day: 6, hour: 8)
    private let members = CohabitantMemberList(
        value: [
            .init(id: "own", userName: "たろう"),
            .init(id: "partnerA", userName: "はなこ"),
            .init(id: "partnerB", userName: "じろう"),
        ],
        ownId: "own"
    )

    /// `requesterId`から自分へのお願い。`hour`時にお願いされた
    private func requestToOwn(from requesterId: String, hour: Int) -> HouseworkRequest {
        .init(
            requesteeId: "own",
            requesterId: requesterId,
            requestedAt: .previewDate(year: 2026, month: 10, day: 6, hour: hour)
        )
    }

    private func make(_ items: [HouseworkItem]) -> ReceivedRequestSummary {
        let byDate = Dictionary(grouping: items) { $0.indexedDate }
        return ReceivedRequestSummary.make(
            storedAllItems: StoredAllHouseworkList(value: byDate.values.map(DailyHouseworkList.makeForTest(items:))),
            members: members,
            ownUserId: "own",
            now: now,
            calendar: calendar
        )
    }

    @Test("今日の未完了の家事で自分がお願いされているものを、お願いされた日時の新しい順に並べ、お願いした人をメンバー一覧の順に並べる")
    func make_requestsToOwn_returnsNewestFirst() {
        // Arrange
        let items: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: today, title: "洗濯", request: requestToOwn(from: "partnerB", hour: 6)),
            .makeForTest(id: 2, indexedDate: today, title: "ゴミ出し", request: requestToOwn(from: "partnerA", hour: 7)),
        ]

        // Act
        let actual = make(items)

        // Assert
        #expect(actual == .init(houseworkTitles: ["ゴミ出し", "洗濯"], requesterNames: ["はなこ", "じろう"]))
    }

    @Test("同居人へのお願い・済んだ家事・今日でない家事のお願いは数えない")
    func make_otherRequests_returnsEmpty() {
        // Arrange
        let yesterday = Date.previewDate(year: 2026, month: 10, day: 5)
        let items: [HouseworkItem] = [
            .makeForTest(
                id: 1,
                indexedDate: today,
                title: "洗濯",
                request: .init(requesteeId: "partnerA", requesterId: "own", requestedAt: now)
            ),
            .makeForTest(
                id: 2,
                indexedDate: today,
                title: "ゴミ出し",
                state: .completed,
                executorId: "own",
                request: requestToOwn(from: "partnerA", hour: 7)
            ),
            .makeForTest(id: 3, indexedDate: yesterday, title: "掃除", request: requestToOwn(from: "partnerA", hour: 7)),
        ]

        // Act
        let actual = make(items)

        // Assert
        #expect(actual == .init(houseworkTitles: [], requesterNames: []))
    }

    @Test("お願いした人がグループを抜けていたら、名前を出さない")
    func make_requesterLeft_omitsName() {
        // Arrange
        let items: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: today, title: "洗濯", request: requestToOwn(from: "leftMember", hour: 6)),
        ]

        // Act
        let actual = make(items)

        // Assert
        #expect(actual == .init(houseworkTitles: ["洗濯"], requesterNames: []))
    }

}
