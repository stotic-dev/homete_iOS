//
//  HouseworkListStoreOptimisticTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Observation
import Testing

@MainActor
struct HouseworkListStoreOptimisticTest {

    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitantId")
    private let day = Date.previewDate(year: 2026, month: 1, day: 1)
    private let now = Date.previewDate(year: 2026, month: 1, day: 1, hour: 9)

    private var laundry: HouseworkItem {
        .makeForTest(id: "laundry", indexedDate: day, title: "洗濯", point: 10)
    }

    private var dishesCompletedByPartner: HouseworkItem {
        .makeForTest(id: "dishes", indexedDate: day, title: "皿洗い", point: 5, state: .completed, executorId: "partner")
    }

    @Test("完了にすると、関数を呼ぶ前に、完了にした家事を画面に出す")
    func complete_showsBeforeResponse() async throws {
        // Arrange

        let observed = TestBox<StoredAllHouseworkList?>(value: nil)
        let storeBox = TestBox<HouseworkListStore?>(value: nil)
        let store = makeStore(commandClient: .init(complete: { commands, _ in
            observed.value = await MainActor.run { storeBox.value?.items }
            return commands.map { .init(houseworkId: $0.item.id, executors: [.solo(userId: "own", point: 12)]) }
        }))
        storeBox.value = store
        let expected = list([
            .makeForTest(
                id: "laundry",
                indexedDate: day,
                title: "洗濯",
                point: 10,
                state: .completed,
                executors: [.init(userId: "own", percentage: 100, point: 12)],
                effort: .hard,
                executedAt: now
            ),
            dishesCompletedByPartner,
        ])

        // Act

        try await store.complete(
            target: laundry,
            reporter: account,
            executors: nil,
            effort: .hard,
            comment: "",
            cohabitantId: "cohabitantId",
            isRegistered: true,
            step: .board
        )

        // Assert

        #expect(observed.value == expected)
    }

    @Test("担当者と割合を選んで完了にすると、サーバーと同じ規則でポイントを配った担当者を画面に出す")
    func complete_allocatesPointsLikeServer() async throws {
        // Arrange

        let observed = TestBox<StoredAllHouseworkList?>(value: nil)
        let storeBox = TestBox<HouseworkListStore?>(value: nil)
        let store = makeStore(commandClient: .init(complete: { commands, _ in
            observed.value = await MainActor.run { storeBox.value?.items }
            return commands.map { .init(houseworkId: $0.item.id, executors: []) }
        }))
        storeBox.value = store
        // 10ptを1:2で配ると3.33…と6.66…。切り捨てた3と6の残りの1ptは、小数部分が大きい2人目へ配る
        let expected = list([
            .makeForTest(
                id: "laundry",
                indexedDate: day,
                title: "洗濯",
                point: 10,
                state: .completed,
                executors: [
                    .init(userId: "own", percentage: 33, point: 3),
                    .init(userId: "partner", percentage: 67, point: 7),
                ],
                executedAt: now
            ),
            dishesCompletedByPartner,
        ])

        // Act

        try await store.complete(
            target: laundry,
            reporter: account,
            executors: [.init(userId: "own", percentage: 33), .init(userId: "partner", percentage: 67)],
            effort: .normal,
            comment: "",
            cohabitantId: "cohabitantId",
            isRegistered: true,
            step: .board
        )

        // Assert

        #expect(observed.value == expected)
    }

    @Test("関数が失敗したら、その操作の分だけ画面を元に戻してエラーを投げる")
    func complete_failure_reverts() async {
        // Arrange

        let store = makeStore(commandClient: .init(complete: { _, _ in throw DomainError.noNetwork }))
        let expected = RevertResult(error: .noNetwork, items: list([laundry, dishesCompletedByPartner]))

        // Act

        var thrown: DomainError?
        do {
            try await store.complete(
                target: laundry,
                reporter: account,
                executors: nil,
                effort: .normal,
                comment: "",
                cohabitantId: "cohabitantId",
                isRegistered: true,
                step: .board
            )
        } catch {
            thrown = DomainError.make(error)
        }

        // Assert

        #expect(RevertResult(error: thrown, items: store.items) == expected)
    }

    @Test("同じ家事を続けて操作すると、関数は操作した順に1つずつ呼び、後の操作の変更を出す")
    func stackedOperations_callInOrder() async throws {
        // Arrange

        let calls = TestBox<[String]>(value: [])
        let firstStarted = AsyncStream<Void>.makeStream()
        let releaseFirst = AsyncStream<Void>.makeStream()
        let store = makeStore(commandClient: .init(
            complete: { commands, _ in
                calls.value.append("complete:start")
                firstStarted.continuation.yield()
                for await _ in releaseFirst.stream {
                    break
                }
                calls.value.append("complete:end")
                return commands.map { .init(houseworkId: $0.item.id, executors: []) }
            },
            returnToIncomplete: { _, _ in calls.value.append("returnToIncomplete") }
        ))
        let first = Task {
            try await store.complete(
                target: laundry,
                reporter: account,
                executors: nil,
                effort: .normal,
                comment: "",
                cohabitantId: "cohabitantId",
                isRegistered: true,
                step: .board
            )
        }
        for await _ in firstStarted.stream {
            break
        }

        // Act

        let itemsChanged = AsyncStream<Void>.makeStream()
        withObservationTracking {
            _ = store.items
        } onChange: {
            itemsChanged.continuation.yield()
        }
        let second = Task {
            try await store.returnToIncomplete(target: laundry, cohabitantId: "cohabitantId", step: .board)
        }
        for await _ in itemsChanged.stream {
            break
        }
        let itemsWhileWaiting = store.items
        releaseFirst.continuation.yield()
        try await first.value
        try await second.value

        // Assert

        #expect(StackedResult(calls: calls.value, itemsWhileWaiting: itemsWhileWaiting) == .init(
            calls: ["complete:start", "complete:end", "returnToIncomplete"],
            itemsWhileWaiting: list([laundry, dishesCompletedByPartner])
        ))
    }

    @Test("もう一度やるにすると、関数を呼ぶ前に、操作した人が担当した家事を仮のIDで足す")
    func redo_insertsBeforeResponse() async throws {
        // Arrange

        let observed = TestBox<StoredAllHouseworkList?>(value: nil)
        let storeBox = TestBox<HouseworkListStore?>(value: nil)
        let store = makeStore(
            items: [dishesCompletedByPartner],
            commandClient: .init(redo: { _, _ in
                observed.value = await MainActor.run { storeBox.value?.items }
            })
        )
        storeBox.value = store
        let expected = list([
            dishesCompletedByPartner,
            .makeForTest(
                id: "temporary",
                indexedDate: day,
                title: "皿洗い",
                point: 5,
                state: .completed,
                executorId: "own",
                executedAt: now,
                createdAt: now
            ),
        ])

        // Act

        try await store.redo(
            target: dishesCompletedByPartner,
            reporter: account,
            cohabitantId: "cohabitantId",
            step: .board
        )

        // Assert

        #expect(observed.value == expected)
    }

    @Test("もう一度やるで足した家事が保存される前に操作すると、関数を呼ばずに、保存中のエラーを投げる")
    func operateOnTemporaryItem_throwsNotSavedYet() async throws {
        // Arrange

        let calls = TestBox<[String]>(value: [])
        let store = makeStore(
            items: [dishesCompletedByPartner],
            commandClient: .init(
                redo: { _, _ in calls.value.append("redo") },
                returnToIncomplete: { _, _ in calls.value.append("returnToIncomplete") }
            )
        )
        try await store.redo(
            target: dishesCompletedByPartner,
            reporter: account,
            cohabitantId: "cohabitantId",
            step: .board
        )
        let temporary = try #require(store.items.value.first?.items.last)

        // Act

        let error = await #expect(throws: DomainError.self) {
            try await store.returnToIncomplete(target: temporary, cohabitantId: "cohabitantId", step: .board)
        }

        // Assert

        #expect(TemporaryResult(error: error, calls: calls.value)
            == .init(error: .houseworkNotSavedYet, calls: ["redo"]))
    }

    @Test("ありがとうを送ると、関数を呼ぶ前に、送ったありがとうを画面に出す")
    func sendThanks_showsBeforeResponse() async throws {
        // Arrange

        let observed = TestBox<StoredAllHouseworkList?>(value: nil)
        let storeBox = TestBox<HouseworkListStore?>(value: nil)
        let store = makeStore(commandClient: .init(sendThanks: { houseworkIds, _, _ in
            observed.value = await MainActor.run { storeBox.value?.items }
            return houseworkIds.map { _ in .recorded }
        }))
        storeBox.value = store
        let expected = list([
            laundry,
            .makeForTest(
                id: "dishes",
                indexedDate: day,
                title: "皿洗い",
                point: 5,
                state: .completed,
                executorId: "partner",
                thanks: ["own": .init(comment: "助かったよ", sentAt: now)]
            ),
        ])

        // Act

        try await store.sendThanks(
            target: dishesCompletedByPartner,
            sender: account,
            comment: "助かったよ",
            cohabitantId: "cohabitantId",
            step: .board
        )

        // Assert

        #expect(observed.value == expected)
    }

    @Test("ありがとうを送って、サーバーが記録しなかったら、出したありがとうを応答で取り消す")
    func sendThanks_skipped_reverts() async throws {
        // Arrange

        let store = makeStore(commandClient: .init(sendThanks: { houseworkIds, _, _ in
            houseworkIds.map { _ in .skipped }
        }))

        // Act

        let isFirstThanks = try await store.sendThanks(
            target: dishesCompletedByPartner,
            sender: account,
            comment: nil,
            cohabitantId: "cohabitantId",
            step: .board
        )

        // Assert

        #expect(SkippedThanksResult(isFirstThanks: isFirstThanks, items: store.items)
            == .init(isFirstThanks: false, items: list([laundry, dishesCompletedByPartner])))
    }

    @Test("まとめてありがとうを送ったとき、サーバーが記録しなかった家事は、応答で元に戻す")
    func sendThanksBulk_skipped_reverts() async throws {
        // Arrange

        let towels = HouseworkItem.makeForTest(
            id: "towels",
            indexedDate: day,
            title: "タオル",
            point: 3,
            state: .completed,
            executorId: "partner"
        )
        let store = makeStore(
            items: [dishesCompletedByPartner, towels],
            commandClient: .init(sendThanks: { _, _, _ in [.recorded, .skipped] })
        )
        let expected = list([
            .makeForTest(
                id: "dishes",
                indexedDate: day,
                title: "皿洗い",
                point: 5,
                state: .completed,
                executorId: "partner",
                thanks: ["own": .init(comment: nil, sentAt: now)]
            ),
            towels,
        ])

        // Act

        try await store.sendThanksBulk(
            targets: [dishesCompletedByPartner, towels],
            sender: account,
            cohabitantId: "cohabitantId",
            step: .board
        )

        // Assert

        #expect(store.items == expected)
    }

}

// MARK: - お願いを送る順番

extension HouseworkListStoreOptimisticTest {

    @Test("未完了に戻した直後にお願いすると、未完了に戻す関数を呼び終えてから、お願いの関数を呼ぶ")
    func requestAfterReturnToIncomplete_waitsForPreviousCommand() async throws {
        // Arrange

        let calls = TestBox<[String]>(value: [])
        let returnStarted = AsyncStream<Void>.makeStream()
        let releaseReturn = AsyncStream<Void>.makeStream()
        let store = makeStore(commandClient: .init(
            returnToIncomplete: { _, _ in
                calls.value.append("returnToIncomplete:start")
                returnStarted.continuation.yield()
                for await _ in releaseReturn.stream {
                    break
                }
                calls.value.append("returnToIncomplete:end")
            },
            request: { commands, requesteeId, _ in
                calls.value.append("request:\(commands.map(\.item.id)):\(requesteeId)")
            }
        ))
        let returned = Task {
            try await store.returnToIncomplete(
                target: dishesCompletedByPartner,
                cohabitantId: "cohabitantId",
                step: .board
            )
        }
        for await _ in returnStarted.stream {
            break
        }

        // Act

        let requested = Task {
            try await store.request(
                targets: [dishesCompletedByPartner],
                requesteeId: "partner",
                operatorId: "own",
                cohabitantId: "cohabitantId",
                step: .board
            )
        }
        // 順番を待たなければ、ここでお願いの関数を呼んでいる
        for _ in 0 ..< 20 {
            await Task.yield()
        }
        let callsWhileReturning = calls.value
        releaseReturn.continuation.yield()
        try await returned.value
        try await requested.value

        // Assert

        #expect(RequestOrderResult(callsWhileReturning: callsWhileReturning, calls: calls.value) == .init(
            callsWhileReturning: ["returnToIncomplete:start"],
            calls: ["returnToIncomplete:start", "returnToIncomplete:end", "request:[\"dishes\"]:partner"]
        ))
    }

}

// MARK: - 反映が届かないとき

extension HouseworkListStoreOptimisticTest {

    @Test("成功の応答の後、待っても反映が届かなければ、完了にした家事を外してサーバーの値を出す")
    func reflectionNeverArrives_expiresAfterWaiting() async throws {
        // Arrange

        let waitStarted = AsyncStream<Void>.makeStream()
        let releaseWait = AsyncStream<Void>.makeStream()
        let store = makeStore(
            commandClient: .init(complete: { commands, _ in
                commands.map { .init(houseworkId: $0.item.id, executors: []) }
            }),
            waitBeforeExpiringChange: {
                waitStarted.continuation.yield()
                for await _ in releaseWait.stream {
                    break
                }
            }
        )
        try await store.complete(
            target: laundry,
            reporter: account,
            executors: nil,
            effort: .normal,
            comment: "",
            cohabitantId: "cohabitantId",
            isRegistered: true,
            step: .board
        )
        for await _ in waitStarted.stream {
            break
        }
        let itemsWhileWaiting = store.items

        // Act

        let itemsChanged = AsyncStream<Void>.makeStream()
        withObservationTracking {
            _ = store.items
        } onChange: {
            itemsChanged.continuation.yield()
        }
        releaseWait.continuation.yield()
        for await _ in itemsChanged.stream {
            break
        }

        // Assert

        let completedByOwn = HouseworkItem.makeForTest(
            id: "laundry",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executors: [.init(userId: "own", percentage: 100, point: 10)],
            executedAt: now
        )
        #expect(ExpiryResult(itemsWhileWaiting: itemsWhileWaiting, itemsAfterWaiting: store.items) == .init(
            itemsWhileWaiting: list([completedByOwn, dishesCompletedByPartner]),
            itemsAfterWaiting: list([laundry, dishesCompletedByPartner])
        ))
    }

}

private extension HouseworkListStoreOptimisticTest {

    func makeStore(
        commandClient: HouseworkCommandClient,
        waitBeforeExpiringChange: @escaping @Sendable () async -> Void = { try? await Task.sleep(for: .seconds(10)) }
    ) -> HouseworkListStore {
        makeStore(
            items: [laundry, dishesCompletedByPartner],
            commandClient: commandClient,
            waitBeforeExpiringChange: waitBeforeExpiringChange
        )
    }

    func makeStore(
        items: [HouseworkItem],
        commandClient: HouseworkCommandClient,
        waitBeforeExpiringChange: @escaping @Sendable () async -> Void = { try? await Task.sleep(for: .seconds(10)) }
    ) -> HouseworkListStore {
        HouseworkListStore(
            houseworkCommandClient: commandClient,
            calendar: .japanese,
            now: { [now] in now },
            items: list(items).value,
            idGenerator: { "temporary" },
            waitBeforeExpiringChange: waitBeforeExpiringChange
        )
    }

    func list(_ items: [HouseworkItem]) -> StoredAllHouseworkList {
        .init(value: [.init(items: items, metaData: .init(indexedDate: .init(value: day)))])
    }

}

private struct RevertResult: Equatable {

    let error: DomainError?
    let items: StoredAllHouseworkList

}

private struct StackedResult: Equatable {

    let calls: [String]
    let itemsWhileWaiting: StoredAllHouseworkList

}

private struct TemporaryResult: Equatable {

    let error: DomainError?
    let calls: [String]

}

private struct SkippedThanksResult: Equatable {

    let isFirstThanks: Bool
    let items: StoredAllHouseworkList

}

private struct RequestOrderResult: Equatable {

    let callsWhileReturning: [String]
    let calls: [String]

}

private struct ExpiryResult: Equatable {

    let itemsWhileWaiting: StoredAllHouseworkList
    let itemsAfterWaiting: StoredAllHouseworkList

}
