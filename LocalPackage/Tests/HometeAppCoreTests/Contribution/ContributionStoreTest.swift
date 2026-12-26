//
//  ContributionStoreTest.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/04/27.
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct ContributionStoreTest {

    private let inputCohabitantId = "cohabitantId"
    private let calendar = Calendar.japanese

}

extension ContributionStoreTest {

    @Test("HouseworkManagerがフェッチしたアイテムを流すと完了済みのみcontributionに反映される")
    func startObserving_updatesContributionWithOnlyCompletedItems() async {
        // Arrange
        let now = Date()
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let items: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: jan10, point: 30, state: .completed, executorId: "alice"),
            .makeForTest(id: 2, indexedDate: jan10, point: 20, state: .incomplete, executorId: "alice"),
        ]
        let (stream, _) = AsyncThrowingStream<[HouseworkItem], Error>.makeStream()

        let manager = HouseworkManager(
            houseworkClient: .init(
                snapshotListenerHandler: { _, _, _, _ in stream },
                fetchItemsHandler: { _, _, _ in items }
            )
        )

        let store = ContributionStore(houseworkManager: manager, calendar: calendar)

        let waiterForContribution = Task {
            await withCheckedContinuation { continuation in
                ObservationHelper.continuousObservationTracking {
                    store.contiribution
                } onChange: {
                    continuation.resume(returning: ())
                }
            }
        }

        // Act
        await manager.setupObserver(
            currentTime: now,
            cohabitantId: inputCohabitantId,
            calendar: calendar,
            storagePolicy: .premium
        )
        await waiterForContribution.value

        // Assert: 完了済み家事のみ集計される
        let expectedContribution = HouseworkContribution.makeForTest(
            list: ["alice": [.init(indexedDay: jan10, point: .init(value: 30))]],
            calendar: calendar
        )
        #expect(store.contiribution == expectedContribution)
    }

    @Test("HouseworkManagerが失敗を流すと、ロード状態が失敗になる")
    func startObserving_updatesLoadStateToFailed() async {
        // Arrange
        let now = Date()
        let (stream, streamContinuation) = AsyncThrowingStream<[HouseworkItem], Error>.makeStream()

        let manager = HouseworkManager(
            houseworkClient: .init(
                snapshotListenerHandler: { _, _, _, _ in stream },
                fetchItemsHandler: { _, _, _ in [] }
            )
        )

        let store = ContributionStore(houseworkManager: manager, calendar: calendar)

        await manager.setupObserver(
            currentTime: now,
            cohabitantId: inputCohabitantId,
            calendar: calendar,
            storagePolicy: .premium
        )

        // Act
        streamContinuation.finish(throwing: DomainError.noNetwork)

        // Assert
        // 失敗がManager経由でStoreに届くまで、各タスクに実行機会を与える
        for _ in 0 ..< 100 where store.loadState != .failed(.noNetwork) {
            await Task.yield()
        }
        #expect(store.loadState == .failed(.noNetwork))
    }

    @Test("購読した家事を最初に反映するまで、waitUntilLoadedは戻らない")
    func waitUntilLoaded_returnsAfterFirstReflection() async {
        // Arrange
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let items: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: jan10, point: 30, state: .completed, executorId: "alice"),
        ]
        // 初回のフェッチを終えた状態から始め、購読の直後に家事が流れるようにする
        let manager = HouseworkManager(
            houseworkClient: .init(),
            allItems: items,
            fetchedRange: jan10 ... jan10
        )
        let store = ContributionStore(houseworkManager: manager, calendar: calendar)

        // Act
        await store.waitUntilLoaded()

        // Assert
        let expectedContribution = HouseworkContribution.makeForTest(
            list: ["alice": [.init(indexedDay: jan10, point: .init(value: 30))]],
            calendar: calendar
        )
        #expect(store.contiribution == expectedContribution)
        #expect(store.loadState == .loaded)
    }

    @Test("取得済みより前を追加でフェッチすると、フェッチした家事をcontributionに反映してから戻る")
    func fetchIfNeeded_reflectsFetchedItemsBeforeReturning() async {
        // Arrange
        let dec10 = Date.previewDate(year: 2025, month: 12, day: 10)
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let olderItems: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: dec10, point: 20, state: .completed, executorId: "alice"),
        ]
        let manager = HouseworkManager(
            houseworkClient: .init(fetchItemsHandler: { _, _, _ in olderItems }),
            allItems: [.makeForTest(id: 2, indexedDate: jan10, point: 30, state: .completed, executorId: "alice")],
            fetchedRange: jan10 ... jan10
        )
        let store = ContributionStore(houseworkManager: manager, calendar: calendar)
        await store.waitUntilLoaded()

        // Act
        await store.fetchIfNeeded(until: dec10, cohabitantId: inputCohabitantId, calendar: calendar)

        // Assert
        let expectedContribution = HouseworkContribution.makeForTest(
            list: ["alice": [
                .init(indexedDay: dec10, point: .init(value: 20)),
                .init(indexedDay: jan10, point: .init(value: 30)),
            ]],
            calendar: calendar
        )
        #expect(store.contiribution == expectedContribution)
    }

    @Test("家事が変わったあと、waitUntilUpToDateは変わった家事の集計をcontributionに反映し終えてから戻る")
    func waitUntilUpToDate_returnsAfterReflectingLatestItems() async {
        // Arrange
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let jan11 = Date.previewDate(year: 2026, month: 1, day: 11)
        let manager = HouseworkManager(
            houseworkClient: .init(fetchItemsHandler: { _, _, _ in
                [.makeForTest(id: 2, indexedDate: jan11, point: 20, state: .completed, executorId: "alice")]
            }),
            allItems: [.makeForTest(id: 1, indexedDate: jan10, point: 30, state: .completed, executorId: "alice")],
            fetchedRange: jan10 ... jan11
        )
        let store = ContributionStore(houseworkManager: manager, calendar: calendar)
        await store.waitUntilLoaded()
        await manager.reloadUnobservedDays([jan11], cohabitantId: inputCohabitantId, calendar: calendar)

        // Act
        await store.waitUntilUpToDate()

        // Assert
        let expectedContribution = HouseworkContribution.makeForTest(
            list: ["alice": [
                .init(indexedDay: jan10, point: .init(value: 30)),
                .init(indexedDay: jan11, point: .init(value: 20)),
            ]],
            calendar: calendar
        )
        #expect(store.contiribution == expectedContribution)
    }

}
