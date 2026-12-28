//
//  HouseworkPendingChangesExpiryTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

/// サーバーが決める値や、途中のスナップショットを取りこぼしたときに、楽観的な変更が残り続けないこと
struct HouseworkPendingChangesExpiryTest {

    private let day = Date.previewDate(year: 2026, month: 1, day: 1)

    /// サーバーにある、自分が完了にした洗濯
    private var laundryCompletedOnServer: HouseworkItem {
        .makeForTest(
            id: "laundry",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own",
            executedAt: .previewDate(year: 2026, month: 1, day: 1, hour: 8)
        )
    }

    private var laundry: HouseworkItem {
        .makeForTest(id: "laundry", indexedDate: day, title: "洗濯", point: 10)
    }

    /// 端末で完了にした洗濯（完了日時は端末の時計で決めるので、サーバーとは違う）
    private var laundryCompletedLocally: HouseworkItem {
        .makeForTest(
            id: "laundry",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own",
            executedAt: .previewDate(year: 2026, month: 1, day: 1, hour: 9)
        )
    }

    private var helpers: [HouseworkExecutor] {
        [.init(userId: "own", percentage: 50, point: 5), .init(userId: "partner", percentage: 50, point: 5)]
    }

    /// 端末で完了にした洗濯に、手伝った人を足したもの
    private var laundryWithHelpersLocally: HouseworkItem {
        .makeForTest(
            id: "laundry",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executors: helpers,
            executedAt: .previewDate(year: 2026, month: 1, day: 1, hour: 9)
        )
    }

    @Test("未完了に戻す・完了・手伝った人の追加と続け、最後の値だけが届いたら、サーバーの完了日時が違っても全部外す")
    func stacked_onlyFinalValueWithServerTime_settlesAll() {
        // Arrange

        let server = list([laundryCompletedOnServer])
        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundry]), for: 0)
        changes.markSent(0, server: server)
        changes.add(.replacing([laundryCompletedLocally]), for: 1)
        changes.add(.replacing([laundryWithHelpersLocally]), for: 2)
        changes.markSucceeded(0, server: server)
        changes.markSent(1, server: server)
        changes.markSucceeded(1, server: server)
        changes.markSent(2, server: server)
        changes.markSucceeded(2, server: server)
        // サーバーが決めた完了日時（10時）で、手伝った人を足した洗濯だけが届いた
        let reflected = list([
            HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: day,
                title: "洗濯",
                point: 10,
                state: .completed,
                executors: helpers,
                executedAt: .previewDate(year: 2026, month: 1, day: 1, hour: 10)
            ),
        ])

        // Act

        changes.receive(reflected)

        // Assert

        #expect(ChangesResult(applied: changes.applied(to: reflected), isEmpty: changes.isEmpty)
            == .init(applied: reflected, isEmpty: true))
    }

    @Test("成功の応答から時間がたっても反映が届いたと分からなければ、変更を外してサーバーの値を出す")
    func expire_afterResponse_serverWins() {
        // Arrange

        let server = list([laundry])
        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundryCompletedLocally]), for: 0)
        changes.markSent(0, server: server)
        changes.markSucceeded(0, server: server)

        // Act

        changes.expire(0, server: server)

        // Assert

        #expect(ChangesResult(applied: changes.applied(to: server), isEmpty: changes.isEmpty)
            == .init(applied: server, isEmpty: true))
    }

    @Test("後の操作の変更を時間がたって外したら、同じ家事への前の操作の変更も外す")
    func expire_laterOperation_removesEarlierOnSameItem() {
        // Arrange

        let server = list([laundryCompletedOnServer])
        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundry]), for: 0)
        changes.markSent(0, server: server)
        changes.markSucceeded(0, server: server)
        changes.add(.replacing([laundryCompletedLocally]), for: 1)
        changes.markSent(1, server: server)
        changes.markSucceeded(1, server: server)

        // Act

        changes.expire(1, server: server)

        // Assert

        #expect(ChangesResult(applied: changes.applied(to: server), isEmpty: changes.isEmpty)
            == .init(applied: server, isEmpty: true))
    }

    @Test("前の操作の変更を時間がたって外しても、同じ家事への後の操作の変更は出し続ける")
    func expire_earlierOperation_keepsLater() {
        // Arrange

        let server = list([laundryCompletedOnServer])
        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundry]), for: 0)
        changes.markSent(0, server: server)
        changes.markSucceeded(0, server: server)
        changes.add(.replacing([laundryWithHelpersLocally]), for: 1)
        changes.markSent(1, server: server)

        // Act

        changes.expire(0, server: server)

        // Assert

        #expect(changes.applied(to: server) == list([laundryWithHelpersLocally]))
    }

}

private extension HouseworkPendingChangesExpiryTest {

    func list(_ items: [HouseworkItem]) -> StoredAllHouseworkList {
        .init(value: [.init(items: items, metaData: .init(indexedDate: .init(value: day)))])
    }

}

private struct ChangesResult: Equatable {

    let applied: StoredAllHouseworkList
    let isEmpty: Bool

}
