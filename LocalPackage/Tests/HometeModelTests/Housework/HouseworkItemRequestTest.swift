//
//  HouseworkItemRequestTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeModel
import Testing

struct HouseworkItemRequestTest {

    static let date = Date(timeIntervalSinceReferenceDate: .zero)
    static let request = HouseworkRequest(
        requesteeId: "userB",
        requesterId: "userA",
        requestedAt: Date(timeIntervalSinceReferenceDate: 100)
    )

    // MARK: - 状態を変えてもお願いを残す

    @Test("完了にしても、お願いは残る")
    func updateCompleted_keepsRequest() {
        // Arrange
        let item = HouseworkItem.makeForTest(id: 1, indexedDate: Self.date, point: 10, request: Self.request)

        // Act
        let actual = item.updateCompleted(
            at: Self.date,
            executors: [.solo(userId: "userB", point: 10)],
            effort: .normal
        )

        // Assert
        let expected = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: Self.date,
            point: 10,
            state: .completed,
            executorId: "userB",
            executedAt: Self.date,
            request: Self.request
        )
        #expect(actual == expected)
    }

    @Test("手伝った人を足しても、お願いは残る")
    func updateExecutors_keepsRequest() {
        // Arrange
        let item = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: Self.date,
            point: 10,
            state: .completed,
            executorId: "userB",
            executedAt: Self.date,
            request: Self.request
        )
        let executors = [
            HouseworkExecutor(userId: "userB", percentage: 50, point: 5),
            HouseworkExecutor(userId: "userA", percentage: 50, point: 5),
        ]

        // Act
        let actual = item.updateExecutors(executors)

        // Assert
        let expected = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: Self.date,
            point: 10,
            state: .completed,
            executors: executors,
            executedAt: Self.date,
            request: Self.request
        )
        #expect(actual == expected)
    }

    @Test("未完了に戻しても、お願いは残る")
    func updateIncomplete_keepsRequest() {
        // Arrange
        let item = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: Self.date,
            point: 10,
            state: .completed,
            executorId: "userB",
            executedAt: Self.date,
            request: Self.request
        )

        // Act
        let actual = item.updateIncomplete()

        // Assert
        let expected = HouseworkItem.makeForTest(id: 1, indexedDate: Self.date, point: 10, request: Self.request)
        #expect(actual == expected)
    }

    @Test("やらないにしても、お願いは残る")
    func updateNotTodo_keepsRequest() {
        // Arrange
        let item = HouseworkItem.makeForTest(id: 1, indexedDate: Self.date, request: Self.request)

        // Act
        let actual = item.updateNotTodo()

        // Assert
        let expected = HouseworkItem.makeForTest(id: 1, indexedDate: Self.date, state: .notTodo, request: Self.request)
        #expect(actual == expected)
    }

    @Test("作成日時を付けても、お願いは残る")
    func updateCreatedAt_keepsRequest() {
        // Arrange
        let item = HouseworkItem.makeForTest(id: 1, indexedDate: Self.date, request: Self.request)

        // Act
        let actual = item.updateCreatedAt(Self.date)

        // Assert
        let expected = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: Self.date,
            createdAt: Self.date,
            request: Self.request
        )
        #expect(actual == expected)
    }

    @Test("メモを更新しても、お願いは残る")
    func updateMemo_keepsRequest() throws {
        // Arrange
        let item = HouseworkItem.makeForTest(id: 1, indexedDate: Self.date, request: Self.request)

        // Act
        let actual = try item.updateMemo(.empty, limitPolicy: .free)

        // Assert
        let expected = HouseworkItem.makeForTest(id: 1, indexedDate: Self.date, memo: .empty, request: Self.request)
        #expect(actual == expected)
    }

    @Test("同じIDのまま別の日へまわしても、お願いは残る")
    func postponed_keepsRequest() {
        // Arrange
        let destinationDate = Self.date.addingTimeInterval(86400)
        let item = HouseworkItem.makeForTest(id: 1, indexedDate: Self.date, request: Self.request)

        // Act
        let actual = item.postponed(to: .init(indexedDate: .init(value: destinationDate)))

        // Assert
        let expected = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: destinationDate,
            postponedFrom: .init(value: Self.date),
            request: Self.request
        )
        #expect(actual == expected)
    }

    @Test("もう一度やった家事は、お願いを引き継がない")
    func makeRedone_doesNotInheritRequest() {
        // Arrange
        let item = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: Self.date,
            point: 10,
            state: .completed,
            executorId: "userB",
            executedAt: Self.date,
            request: Self.request
        )

        // Act
        let actual = item.makeRedone(id: "id2", at: Self.date, executor: "userA")

        // Assert
        let expected = HouseworkItem.makeForTest(
            id: 2,
            indexedDate: Self.date,
            point: 10,
            state: .completed,
            executorId: "userA",
            executedAt: Self.date,
            createdAt: Self.date
        )
        #expect(actual == expected)
    }

    // MARK: - Codable

    @Test("お願いし直したドキュメントは、最初にお願いした人も読む")
    func decode_reassignedRequest_returnsOriginalRequester() throws {
        // Arrange
        let json = Data("""
        {
            "id": "id1",
            "indexedDate": { "value": 0 },
            "title": "洗濯",
            "point": 100,
            "state": { "incomplete": {} },
            "request": {
                "requesteeId": "userC",
                "requesterId": "userB",
                "originalRequesterId": "userA",
                "requestedAt": 100
            }
        }
        """.utf8)

        // Act
        let actual = try JSONDecoder().decode(HouseworkItem.self, from: json)

        // Assert
        let expected = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: Self.date,
            title: "洗濯",
            request: .init(
                requesteeId: "userC",
                requesterId: "userB",
                requestedAt: Date(timeIntervalSinceReferenceDate: 100),
                originalRequesterId: "userA"
            )
        )
        #expect(actual == expected)
    }

    @Test("最初にお願いした人の無いドキュメントは、最後にお願いした人を最初にお願いした人として読む")
    func decode_withRequest_returnsRequest() throws {
        // Arrange
        let json = Data("""
        {
            "id": "id1",
            "indexedDate": { "value": 0 },
            "title": "洗濯",
            "point": 100,
            "state": { "incomplete": {} },
            "request": { "requesteeId": "userB", "requesterId": "userA", "requestedAt": 100 }
        }
        """.utf8)

        // Act
        let actual = try JSONDecoder().decode(HouseworkItem.self, from: json)

        // Assert
        let expected = HouseworkItem.makeForTest(id: 1, indexedDate: Self.date, title: "洗濯", request: Self.request)
        #expect(actual == expected)
    }

    @Test("お願いの無いドキュメントは、お願いなしとして読む")
    func decode_withoutRequest_returnsNilRequest() throws {
        // Arrange
        let json = Data("""
        {
            "id": "id1",
            "indexedDate": { "value": 0 },
            "title": "洗濯",
            "point": 100,
            "state": { "incomplete": {} }
        }
        """.utf8)

        // Act
        let actual = try JSONDecoder().decode(HouseworkItem.self, from: json)

        // Assert
        let expected = HouseworkItem.makeForTest(id: 1, indexedDate: Self.date, title: "洗濯")
        #expect(actual == expected)
    }

    @Test("エンコードしてデコードすると、お願いも元に戻る")
    func encodeThenDecode_keepsRequest() throws {
        // Arrange
        let item = HouseworkItem.makeForTest(id: 1, indexedDate: Self.date, request: Self.request)

        // Act
        let data = try JSONEncoder().encode(item)
        let actual = try JSONDecoder().decode(HouseworkItem.self, from: data)

        // Assert
        let expected = HouseworkItem.makeForTest(id: 1, indexedDate: Self.date, request: Self.request)
        #expect(actual == expected)
    }

}
