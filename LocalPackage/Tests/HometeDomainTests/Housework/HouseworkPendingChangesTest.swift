//
//  HouseworkPendingChangesTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

struct HouseworkPendingChangesTest {

    private let day = Date.previewDate(year: 2026, month: 1, day: 1)

    private var laundry: HouseworkItem {
        .makeForTest(id: "laundry", indexedDate: day, title: "洗濯", point: 10)
    }

    /// 自分が完了にした洗濯（楽観的に出す値）
    private var laundryCompletedByOwn: HouseworkItem {
        .makeForTest(id: "laundry", indexedDate: day, title: "洗濯", point: 10, state: .completed, executorId: "own")
    }

    /// サーバーに届いた、完了にした洗濯（完了日時が楽観的に出した値と違う）
    private var laundryCompletedOnServer: HouseworkItem {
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

    private var laundryNotTodo: HouseworkItem {
        .makeForTest(id: "laundry", indexedDate: day, title: "洗濯", point: 10, state: .notTodo)
    }

    private var dishes: HouseworkItem {
        .makeForTest(id: "dishes", indexedDate: day, title: "皿洗い", point: 5)
    }

    // MARK: - 画面に出す値

    @Test("積んだ変更を、サーバーの家事の並びの位置のまま重ねる")
    func applied_replacesInPlace() {
        // Arrange

        var changes = HouseworkPendingChanges()

        // Act

        changes.add(.replacing([laundryCompletedByOwn]), for: 0)

        // Assert

        #expect(changes.applied(to: list([laundry, dishes])) == list([laundryCompletedByOwn, dishes]))
    }

    @Test("一覧に無い家事（まだ登録されていない家事）への変更は、その日の後ろに足す")
    func applied_appendsUnregistered() {
        // Arrange

        var changes = HouseworkPendingChanges()

        // Act

        changes.add(.replacing([laundryCompletedByOwn]), for: 0)

        // Assert

        #expect(changes.applied(to: list([dishes])) == list([dishes, laundryCompletedByOwn]))
    }

    @Test("サーバーにその日の家事が無ければ、その日のリストを作って足す")
    func applied_createsDay() {
        // Arrange

        var changes = HouseworkPendingChanges()

        // Act

        changes.add(.replacing([laundryCompletedByOwn]), for: 0)

        // Assert

        #expect(changes.applied(to: .init(value: [])) == list([laundryCompletedByOwn]))
    }

    // MARK: - 失敗

    @Test("操作が失敗したら、その操作の変更だけを外して元に戻す")
    func markFailed_revertsOnlyThatOperation() {
        // Arrange

        let server = list([laundry, dishes])
        let dishesDone = HouseworkItem.makeForTest(
            id: "dishes",
            indexedDate: day,
            title: "皿洗い",
            point: 5,
            state: .completed,
            executorId: "own"
        )
        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundryCompletedByOwn]), for: 0)
        changes.add(.replacing([dishesDone]), for: 1)
        changes.markSent(0, server: server)

        // Act

        changes.markFailed(0, server: server)

        // Assert

        #expect(changes.applied(to: server) == list([laundry, dishesDone]))
    }

    // MARK: - リスナーの反映

    @Test("関数を呼んだ後にサーバーの家事が変わったら、変更を外してサーバーの値を出す")
    func receive_afterSent_serverWins() {
        // Arrange

        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundryCompletedByOwn]), for: 0)
        changes.markSent(0, server: list([laundry, dishes]))
        let reflected = list([laundryCompletedOnServer, dishes])

        // Act

        changes.receive(reflected)

        // Assert

        #expect(ChangesResult(applied: changes.applied(to: reflected), isEmpty: changes.isEmpty)
            == .init(applied: reflected, isEmpty: true))
    }

    @Test("関数を呼ぶ順番を待っている間は、サーバーの家事が変わっても変更を出し続ける")
    func receive_beforeSent_keeps() {
        // Arrange

        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundryNotTodo]), for: 0)
        let changedByOther = list([laundryCompletedOnServer, dishes])

        // Act

        changes.receive(changedByOther)

        // Assert

        #expect(changes.applied(to: changedByOther) == list([laundryNotTodo, dishes]))
    }

    @Test("成功の応答の後、反映がまだ届いていなければ変更を出し続ける")
    func markSucceeded_beforeReflected_keeps() {
        // Arrange

        let server = list([laundry, dishes])
        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundryCompletedByOwn]), for: 0)
        changes.markSent(0, server: server)

        // Act

        changes.markSucceeded(0, server: server)

        // Assert

        #expect(changes.applied(to: server) == list([laundryCompletedByOwn, dishes]))
    }

    @Test("成功の応答の時点で反映が届いていれば、変更を外してサーバーの値を出す")
    func markSucceeded_afterReflected_serverWins() {
        // Arrange

        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundryCompletedByOwn]), for: 0)
        changes.markSent(0, server: list([laundry, dishes]))
        let reflected = list([laundryCompletedOnServer, dishes])

        // Act

        changes.markSucceeded(0, server: reflected)

        // Assert

        #expect(ChangesResult(applied: changes.applied(to: reflected), isEmpty: changes.isEmpty)
            == .init(applied: reflected, isEmpty: true))
    }

    @Test("成功の応答の後に、その家事の反映を含まないリスナーの値が届いても、変更を出し続ける")
    func receive_afterSucceeded_withoutReflection_keeps() {
        // Arrange

        let server = list([laundry, dishes])
        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundryCompletedByOwn]), for: 0)
        changes.markSent(0, server: server)
        changes.markSucceeded(0, server: server)
        // ほかの日の取り直しや同居人の変更で、洗濯がまだ変わっていない値が届いた
        let dishesDoneByPartner = HouseworkItem.makeForTest(
            id: "dishes",
            indexedDate: day,
            title: "皿洗い",
            point: 5,
            state: .completed,
            executorId: "partner"
        )
        let unrelated = list([laundry, dishesDoneByPartner])

        // Act

        changes.receive(unrelated)

        // Assert

        #expect(changes.applied(to: unrelated) == list([laundryCompletedByOwn, dishesDoneByPartner]))
    }

    @Test("関数を呼んだ後に、サーバーの家事が楽観的に出した値と同じになったら、変更を外す")
    func markSent_sameAsServer_settles() {
        // Arrange

        let server = list([laundryCompletedByOwn, dishes])
        var changes = HouseworkPendingChanges()
        // 書き込んでも値が変わらない操作（同じ担当者のまま手伝った人を保存した、など）
        changes.add(.replacing([laundryCompletedByOwn]), for: 0)

        // Act

        changes.markSent(0, server: server)

        // Assert

        #expect(ChangesResult(applied: changes.applied(to: server), isEmpty: changes.isEmpty)
            == .init(applied: server, isEmpty: true))
    }

    @Test("サーバーが何もしなかった家事の変更は、成功の応答で外す")
    func markSucceeded_skipped_reverts() {
        // Arrange

        let server = list([laundry, dishes])
        let dishesDone = HouseworkItem.makeForTest(
            id: "dishes",
            indexedDate: day,
            title: "皿洗い",
            point: 5,
            state: .completed,
            executorId: "own"
        )
        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundryCompletedByOwn, dishesDone]), for: 0)
        changes.markSent(0, server: server)

        // Act

        changes.markSucceeded(0, server: server, skippedIds: ["dishes"])

        // Assert

        #expect(changes.applied(to: server) == list([laundryCompletedByOwn, dishes]))
    }

    // MARK: - 同じ家事を続けて操作する

    @Test("前の操作の反映だけが届いても、順番を待っている後の操作の変更を出し続ける")
    func stacked_previousReflected_keepsLater() {
        // Arrange

        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundryCompletedByOwn]), for: 0)
        changes.markSent(0, server: list([laundry, dishes]))
        // 完了にした直後に、未完了に戻した
        changes.add(.replacing([laundry]), for: 1)
        let firstReflected = list([laundryCompletedOnServer, dishes])

        // Act

        changes.receive(firstReflected)

        // Assert

        #expect(changes.applied(to: firstReflected) == list([laundry, dishes]))
    }

    @Test("前の操作の応答の後に後の操作を呼び、前の操作の反映だけが届いても、後の操作の変更を出し続ける")
    func stacked_laterSentBeforePreviousReflected_keepsLater() {
        // Arrange

        let server = list([laundry, dishes])
        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundryCompletedByOwn]), for: 0)
        changes.markSent(0, server: server)
        changes.markSucceeded(0, server: server)
        changes.add(.replacing([laundry]), for: 1)
        changes.markSent(1, server: server)
        let firstReflected = list([laundryCompletedOnServer, dishes])

        // Act

        changes.receive(firstReflected)

        // Assert

        #expect(changes.applied(to: firstReflected) == list([laundry, dishes]))
    }

    @Test("後の操作の反映が届いたら、後の操作の変更も外してサーバーの値を出す")
    func stacked_laterReflected_serverWins() {
        // Arrange

        let server = list([laundry, dishes])
        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundryCompletedByOwn]), for: 0)
        changes.markSent(0, server: server)
        changes.markSucceeded(0, server: server)
        changes.add(.replacing([laundry]), for: 1)
        changes.markSent(1, server: server)
        changes.receive(list([laundryCompletedOnServer, dishes]))
        let laundryReturned = HouseworkItem.makeForTest(
            id: "laundry",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            createdAt: .previewDate(year: 2026, month: 1, day: 1, hour: 10)
        )
        let latest = list([laundryReturned, dishes])

        // Act

        changes.receive(latest)

        // Assert

        #expect(ChangesResult(applied: changes.applied(to: latest), isEmpty: changes.isEmpty)
            == .init(applied: latest, isEmpty: true))
    }

    @Test("続けて操作した途中の値が届かず、元と同じ最後の値だけが応答の後に届いたら、両方の変更を外す")
    func stacked_onlyFinalValueReceived_settlesBoth() {
        // Arrange

        let server = list([laundry, dishes])
        var changes = HouseworkPendingChanges()
        // 「やらない」にした直後に、未完了に戻した
        changes.add(.replacing([laundryNotTodo]), for: 0)
        changes.markSent(0, server: server)
        changes.add(.replacing([laundry]), for: 1)
        changes.markSucceeded(0, server: server)
        changes.markSent(1, server: server)
        changes.markSucceeded(1, server: server)

        // Act

        changes.receive(server)

        // Assert

        #expect(ChangesResult(applied: changes.applied(to: server), isEmpty: changes.isEmpty)
            == .init(applied: server, isEmpty: true))
    }

    @Test("前の操作の古い応答が届いても、後の操作の変更を出し続ける")
    func stacked_oldResponse_keepsLater() {
        // Arrange

        let server = list([laundry, dishes])
        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundryCompletedByOwn]), for: 0)
        changes.markSent(0, server: server)
        changes.add(.replacing([laundryNotTodo]), for: 1)

        // Act

        changes.markSucceeded(0, server: server)

        // Assert

        #expect(changes.applied(to: server) == list([laundryNotTodo, dishes]))
    }

    // MARK: - 家事を足す

    @Test("足した家事は、同じ日に同じ名前の家事がサーバーに増えたら、応答の前でも外す")
    func inserting_reflectedBeforeResponse_serverWins() {
        // Arrange

        let laundryDone = HouseworkItem.makeForTest(
            id: "laundry",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "partner"
        )
        let redoneLocally = HouseworkItem.makeForTest(
            id: "temporary",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own"
        )
        let redoneOnServer = HouseworkItem.makeForTest(
            id: "server",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own"
        )
        var changes = HouseworkPendingChanges()
        changes.add(.inserting(redoneLocally), for: 0)
        changes.markSent(0, server: list([laundryDone]))
        let reflected = list([laundryDone, redoneOnServer])

        // Act

        changes.receive(reflected)

        // Assert

        #expect(ChangesResult(applied: changes.applied(to: reflected), isEmpty: changes.isEmpty)
            == .init(applied: reflected, isEmpty: true))
    }

    @Test("まだ登録されていない家事を完了にした直後にもう一度やると、完了の反映が届いても、足した家事を出し続ける")
    func inserting_afterCompletingUnregistered_keeps() {
        // Arrange

        let redoneLocally = HouseworkItem.makeForTest(
            id: "temporary",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own"
        )
        var changes = HouseworkPendingChanges()
        // テンプレートから出している洗濯（サーバーには無い）を完了にし、続けてもう一度やるにした
        changes.add(.replacing([laundryCompletedByOwn]), for: 0)
        changes.markSent(0, server: list([dishes]))
        changes.add(.inserting(redoneLocally), for: 1)
        changes.markSucceeded(0, server: list([dishes]))
        changes.markSent(1, server: list([dishes]))
        // 完了の反映だけが届き、その日の洗濯が1件になった
        let completedReflected = list([dishes, laundryCompletedOnServer])

        // Act

        changes.receive(completedReflected)

        // Assert

        #expect(changes.applied(to: completedReflected) == list([dishes, laundryCompletedOnServer, redoneLocally]))
    }

    @Test("続けてもう一度やった2回分の反映が、1つのスナップショットにまとめて届いても、足した家事を両方外す")
    func inserting_twiceReflectedTogether_settlesBoth() {
        // Arrange

        let first = HouseworkItem.makeForTest(
            id: "temporary1",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own"
        )
        let second = HouseworkItem.makeForTest(
            id: "temporary2",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own"
        )
        let server = list([laundryCompletedOnServer])
        var changes = HouseworkPendingChanges()
        changes.add(.inserting(first), for: 0)
        changes.markSent(0, server: server)
        changes.add(.inserting(second), for: 1)
        changes.markSucceeded(0, server: server)
        changes.markSent(1, server: server)
        changes.markSucceeded(1, server: server)
        let redoneOnServer = ["server1", "server2"].map { id in
            HouseworkItem.makeForTest(
                id: id,
                indexedDate: day,
                title: "洗濯",
                point: 10,
                state: .completed,
                executorId: "own"
            )
        }
        let reflected = list([laundryCompletedOnServer] + redoneOnServer)

        // Act

        changes.receive(reflected)

        // Assert

        #expect(ChangesResult(applied: changes.applied(to: reflected), isEmpty: changes.isEmpty)
            == .init(applied: reflected, isEmpty: true))
    }

    @Test("足した家事は、反映が届くまで、置き換えずにその日の後ろに出す")
    func inserting_appends() {
        // Arrange

        let redoneLocally = HouseworkItem.makeForTest(
            id: "temporary",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own"
        )
        var changes = HouseworkPendingChanges()
        changes.add(.inserting(redoneLocally), for: 0)
        let server = list([laundryCompletedOnServer, dishes])
        changes.markSent(0, server: server)

        // Act

        changes.receive(server)

        // Assert

        #expect(changes.applied(to: server) == list([laundryCompletedOnServer, dishes, redoneLocally]))
    }

}

private extension HouseworkPendingChangesTest {

    func list(_ items: [HouseworkItem]) -> StoredAllHouseworkList {
        .init(value: [.init(items: items, metaData: .init(indexedDate: .init(value: day)))])
    }

}

// MARK: - 未登録の家事に続けた操作

extension HouseworkPendingChangesTest {

    @Test("未登録の家事を完了にして手伝った人を足し、もう一度やった反映がまとめて届いたら、未登録の家事を1件と数えて全部外す")
    func inserting_afterReplacingUnregisteredTwice_countsOnce() {
        // Arrange

        // 手伝った人を足した後の洗濯。サーバーにもこの値で届く
        let laundryWithHelper = HouseworkItem.makeForTest(
            id: "laundry",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "partner"
        )
        let redoneLocally = HouseworkItem.makeForTest(
            id: "temporary",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own"
        )
        // 洗濯はまだ登録されていない（テンプレートから出している）
        let server = list([dishes])
        var changes = HouseworkPendingChanges()
        changes.add(.replacing([laundryCompletedByOwn]), for: 0)
        changes.markSent(0, server: server)
        changes.add(.replacing([laundryWithHelper]), for: 1)
        changes.markSucceeded(0, server: server)
        changes.markSent(1, server: server)
        changes.add(.inserting(redoneLocally), for: 2)
        changes.markSucceeded(1, server: server)
        changes.markSent(2, server: server)
        changes.markSucceeded(2, server: server)
        let redoneOnServer = HouseworkItem.makeForTest(
            id: "server-redo",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own"
        )
        let reflected = list([dishes, laundryWithHelper, redoneOnServer])

        // Act

        changes.receive(reflected)

        // Assert

        #expect(ChangesResult(applied: changes.applied(to: reflected), isEmpty: changes.isEmpty)
            == .init(applied: reflected, isEmpty: true))
    }

    @Test("もう一度やる反映を待つ間に、同じ名前の別の家事が別の日へまわされて減っても、足した家事の反映が届いたら外す")
    func inserting_sameTitleItemPostponed_settlesByNewItem() {
        // Arrange

        let laundryDone = HouseworkItem.makeForTest(
            id: "laundry",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "partner"
        )
        // 同じ日の、同じ名前の未完了の家事（テンプレートから作っていない単発の家事）
        let laundryOneShot = HouseworkItem.makeForTest(id: "laundry-one-shot", indexedDate: day, title: "洗濯", point: 10)
        let redoneLocally = HouseworkItem.makeForTest(
            id: "temporary",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own"
        )
        let redoneOnServer = HouseworkItem.makeForTest(
            id: "server-redo",
            indexedDate: day,
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own"
        )
        var changes = HouseworkPendingChanges()
        changes.add(.inserting(redoneLocally), for: 0)
        changes.markSent(0, server: list([laundryDone, laundryOneShot]))
        // 単発の家事は同じIDのまま翌日へ移り、この日には残らない
        let reflected = list([laundryDone, redoneOnServer])

        // Act

        changes.receive(reflected)

        // Assert

        #expect(ChangesResult(applied: changes.applied(to: reflected), isEmpty: changes.isEmpty)
            == .init(applied: reflected, isEmpty: true))
    }

}

private struct ChangesResult: Equatable {

    let applied: StoredAllHouseworkList
    let isEmpty: Bool

}
