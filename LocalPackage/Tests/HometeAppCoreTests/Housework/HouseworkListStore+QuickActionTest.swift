//
//  HouseworkListStore+QuickActionTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

@MainActor
enum HouseworkListStoreQuickActionTest {

    @MainActor
    struct CompleteCase {}
    @MainActor
    struct RemoveCase {}
    @MainActor
    struct RedoCase {}
    @MainActor
    struct SendThanksCase {}
    @MainActor
    struct ReturnToIncompleteCase {}
    @MainActor
    struct PerformBulkCase {}

}

private let inputCohabitantId = "cohabitantId"
private let inputAccount = Account(id: "ownUserId", userName: "own", cohabitantId: nil)

extension HouseworkListStoreQuickActionTest.CompleteCase {

    @Test(
        "完了にすると、自分だけを担当者にした「ふつう」で完了の関数を呼ぶ。未登録の家事は家事の内容も送る",
        arguments: [true, false]
    )
    func perform_complete(isRegistered: Bool) async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: 1, point: 20, state: .incomplete)
        let calls = TestBox<[[HouseworkCompletionCommand]]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(complete: { commands, cohabitantId in
                #expect(cohabitantId == inputCohabitantId)
                calls.value.append(commands)
            }),
            items: isRegistered ? [.makeForTest(items: [inputItem])] : []
        )
        let expected: [[HouseworkCompletionCommand]] = [[
            .init(
                item: inputItem,
                isRegistered: isRegistered,
                executors: [.solo(userId: inputAccount.id, point: 20)],
                effort: .normal
            ),
        ]]

        // Act

        try await store.perform(
            .complete,
            on: .init(originalItem: inputItem, isRegistered: isRegistered),
            account: inputAccount,
            cohabitantId: inputCohabitantId,
            step: .board
        )

        // Assert

        #expect(calls.value == expected)
    }

}

extension HouseworkListStoreQuickActionTest.RemoveCase {

    @Test("やらないを実行すると、やらないの関数を呼ぶ")
    func perform_remove() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: 1, state: .incomplete)
        let calls = TestBox<[[HouseworkSkipCommand]]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(skip: { commands, _ in calls.value.append(commands) }),
            items: [.makeForTest(items: [inputItem])]
        )
        let expected: [[HouseworkSkipCommand]] = [[.init(item: inputItem, isRegistered: true)]]

        // Act

        try await store.perform(
            .remove,
            on: .init(originalItem: inputItem, isRegistered: true),
            account: inputAccount,
            cohabitantId: inputCohabitantId,
            step: .board
        )

        // Assert

        #expect(calls.value == expected)
    }

}

extension HouseworkListStoreQuickActionTest.RedoCase {

    @Test("もう一度やるを実行すると、元の家事のIDでもう一度やるの関数を呼ぶ")
    func perform_redo() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: 1, state: .completed, executorId: inputAccount.id)
        let calls = TestBox<[String]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(redo: { houseworkId, _ in calls.value.append(houseworkId) }),
            items: [.makeForTest(items: [inputItem])]
        )

        // Act

        try await store.perform(
            .redo,
            on: .init(originalItem: inputItem, isRegistered: true),
            account: inputAccount,
            cohabitantId: inputCohabitantId,
            step: .board
        )

        // Assert

        #expect(calls.value == [inputItem.id])
    }

}

extension HouseworkListStoreQuickActionTest.SendThanksCase {

    @Test("ありがとうを実行すると、コメントなしでありがとうの関数を呼び、初めて記録したとして返す")
    func perform_sendThanks() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(
            id: 1,
            state: .completed,
            executorId: "otherUserId",
            executedAt: .distantPast
        )
        let calls = TestBox<[ThanksCall]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(sendThanks: { houseworkIds, comment, _ in
                calls.value.append(.init(houseworkIds: houseworkIds, comment: comment))
                return [.recorded]
            }),
            items: [.makeForTest(items: [inputItem])]
        )
        let expected = ThanksOutcome(calls: [.init(houseworkIds: [inputItem.id], comment: nil)], isFirst: true)

        // Act

        let isFirst = try await store.perform(
            .sendThanks,
            on: .init(originalItem: inputItem, isRegistered: true),
            account: inputAccount,
            cohabitantId: inputCohabitantId,
            step: .board
        )

        // Assert

        let actual = ThanksOutcome(calls: calls.value, isFirst: isFirst)
        #expect(actual == expected)
    }

}

extension HouseworkListStoreQuickActionTest.ReturnToIncompleteCase {

    @Test("未完了に戻すを実行すると、未完了に戻す関数を呼ぶ")
    func perform_returnToIncomplete() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(
            id: 1,
            state: .completed,
            executorId: "otherUserId",
            executedAt: .distantPast
        )
        let calls = TestBox<[[String]]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(returnToIncomplete: { houseworkIds, _ in calls.value.append(houseworkIds) }),
            items: [.makeForTest(items: [inputItem])]
        )

        // Act

        try await store.perform(
            .returnToIncomplete,
            on: .init(originalItem: inputItem, isRegistered: true),
            account: inputAccount,
            cohabitantId: inputCohabitantId,
            step: .board
        )

        // Assert

        #expect(calls.value == [[inputItem.id]])
    }

}

extension HouseworkListStoreQuickActionTest.PerformBulkCase {

    @Test("一括で完了にすると、選んだ家事をまとめて1回の関数の呼び出しで送る")
    func performBulk_complete_callsOnce() async throws {
        // Arrange

        let indexedDate = Date.previewDate(year: 2026, month: 9, day: 25)
        let inputItems = [
            HouseworkItem.makeForTest(id: 1, indexedDate: indexedDate, state: .incomplete),
            HouseworkItem.makeForTest(id: 2, indexedDate: indexedDate, state: .incomplete),
        ]
        let calls = TestBox<[[HouseworkCompletionCommand]]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(complete: { commands, _ in calls.value.append(commands) }),
            items: [.makeForTest(items: inputItems)]
        )
        let expected: [[HouseworkCompletionCommand]] = [[
            .init(
                item: inputItems[0],
                isRegistered: true,
                executors: [.solo(userId: inputAccount.id, point: inputItems[0].point)],
                effort: .normal
            ),
            .init(
                item: inputItems[1],
                isRegistered: true,
                executors: [.solo(userId: inputAccount.id, point: inputItems[1].point)],
                effort: .normal
            ),
        ]]

        // Act

        try await store.performBulk(
            .complete,
            on: inputItems.map { .init(originalItem: $0, isRegistered: true) },
            account: inputAccount,
            cohabitantId: inputCohabitantId,
            step: .board
        )

        // Assert

        #expect(calls.value == expected)
    }

    @Test("一括でありがとうを伝えると、選んだ家事をまとめて1回の関数の呼び出しで送り、初めて記録したとして返す")
    func performBulk_sendThanks_callsOnceAndReturnsTrue() async throws {
        // Arrange

        let indexedDate = Date.previewDate(year: 2026, month: 9, day: 25)
        let inputItems = [
            HouseworkItem.makeForTest(id: 1, indexedDate: indexedDate, state: .completed, executorId: "otherUserId"),
            HouseworkItem.makeForTest(id: 2, indexedDate: indexedDate, state: .completed, executorId: "otherUserId"),
        ]
        let calls = TestBox<[ThanksCall]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(sendThanks: { houseworkIds, comment, _ in
                calls.value.append(.init(houseworkIds: houseworkIds, comment: comment))
                return houseworkIds.map { _ in .recorded }
            }),
            items: [.makeForTest(items: inputItems)]
        )
        let expected = ThanksOutcome(calls: [.init(houseworkIds: ["id1", "id2"], comment: nil)], isFirst: true)

        // Act

        let isFirst = try await store.performBulk(
            .sendThanks,
            on: inputItems.map { .init(originalItem: $0, isRegistered: true) },
            account: inputAccount,
            cohabitantId: inputCohabitantId,
            step: .board
        )

        // Assert

        let actual = ThanksOutcome(calls: calls.value, isFirst: isFirst)
        #expect(actual == expected)
    }

    @Test("ありがとう以外のアクションを一括で適用すると、ありがとうを記録したとして返さない")
    func performBulk_otherThanThanks_returnsFalse() async throws {
        // Arrange

        let indexedDate = Date.previewDate(year: 2026, month: 9, day: 25)
        let inputItems = [
            HouseworkItem.makeForTest(id: 1, indexedDate: indexedDate, state: .incomplete),
            HouseworkItem.makeForTest(id: 2, indexedDate: indexedDate, state: .incomplete),
        ]
        let store = HouseworkListStore(items: [.makeForTest(items: inputItems)])

        // Act

        let actual = try await store.performBulk(
            .remove,
            on: inputItems.map { .init(originalItem: $0, isRegistered: true) },
            account: inputAccount,
            cohabitantId: inputCohabitantId,
            step: .board
        )

        // Assert

        #expect(actual == false)
    }

}

private struct ThanksCall: Equatable {

    let houseworkIds: [String]
    let comment: String?

}

/// ありがとうの関数の呼び出しと、初めて記録したかの戻り値
private struct ThanksOutcome: Equatable {

    let calls: [ThanksCall]
    let isFirst: Bool

}
