//
//  HouseworkListStoreBulkTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

@MainActor
enum HouseworkListStoreBulkTest {

    @MainActor
    struct CompleteBulkCase {}
    @MainActor
    struct RemoveBulkCase {}
    @MainActor
    struct ReturnToIncompleteBulkCase {}
    @MainActor
    struct SendThanksBulkCase {}

}

private let inputCohabitantId = "cohabitantId"
private let inputAccount = Account(id: "ownUserId", userName: "own", cohabitantId: nil)
/// `DailyHouseworkList`は先頭の家事の日付でまとめるため、全件を同じ日付にする
private let inputIndexedDate = Date.previewDate(year: 2026, month: 9, day: 25)

private struct WriteError: Error {}

/// 関数の呼び出しと送ったAnalytics
private struct BulkResult<Call: Equatable>: Equatable {

    let calls: [Call]
    let events: [AnalyticsEvent]

}

private struct ThanksCall: Equatable {

    let houseworkIds: [String]
    let comment: String?

}

private struct BulkThanksResult: Equatable {

    let calls: [ThanksCall]
    let events: [AnalyticsEvent]
    let isRecorded: Bool

}

private extension HouseworkItem {

    static func makeForBulkTest(
        id: Int,
        state: HouseworkState,
        executorId: String? = nil,
        thanks: [String: HouseworkThanks] = [:]
    ) -> Self {
        .makeForTest(
            id: id,
            indexedDate: inputIndexedDate,
            state: state,
            executorId: executorId,
            thanks: thanks
        )
    }

}

extension HouseworkListStoreBulkTest.CompleteBulkCase {

    @Test("まとめて完了にすると、1回の関数の呼び出しで全件を自分だけが担当した「ふつう」の家事として送り、件数を付けてAnalyticsを1回送る")
    func completeBulk_callsOnceWithOwnExecutor() async throws {
        // Arrange

        let registeredItem = HouseworkItem.makeForBulkTest(id: 1, state: .incomplete)
        // 一覧に無い家事は、テンプレートから出している（まだ登録されていない）家事として送る
        let unregisteredItem = HouseworkItem.makeForBulkTest(id: 2, state: .incomplete)
        let calls = TestBox<[[HouseworkCompletionCommand]]>(value: [])
        let events = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(complete: { commands, cohabitantId in
                #expect(cohabitantId == inputCohabitantId)
                calls.value.append(commands)
            }),
            analyticsClient: .init(log: { events.value.append($0) }),
            items: [.makeForTest(items: [registeredItem])]
        )
        let expected = BulkResult(
            calls: [[
                HouseworkCompletionCommand(
                    item: registeredItem,
                    isRegistered: true,
                    executors: [.solo(userId: inputAccount.id, point: registeredItem.point)],
                    effort: .normal
                ),
                HouseworkCompletionCommand(
                    item: unregisteredItem,
                    isRegistered: false,
                    executors: [.solo(userId: inputAccount.id, point: unregisteredItem.point)],
                    effort: .normal
                ),
            ]],
            events: [AnalyticsEvent(
                name: "housework",
                parameters: [
                    "action": "complete",
                    "step": "board",
                    "executor_type": "self",
                    "effort": "normal",
                    "result": "success",
                ],
                numericParameters: ["item_count": 2]
            )]
        )

        // Act

        try await store.completeBulk(
            targets: [registeredItem, unregisteredItem],
            reporter: inputAccount,
            cohabitantId: inputCohabitantId,
            step: .board
        )

        // Assert

        let actual = BulkResult(calls: calls.value, events: events.value)
        #expect(actual == expected)
    }

    @Test("関数の呼び出しに失敗すると、失敗のAnalyticsを件数を付けて1回だけ送ってエラーを投げる")
    func completeBulk_failure_logsOnce() async {
        // Arrange

        let inputItems = [
            HouseworkItem.makeForBulkTest(id: 1, state: .incomplete),
            HouseworkItem.makeForBulkTest(id: 2, state: .incomplete),
        ]
        let events = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(complete: { _, _ in throw WriteError() }),
            analyticsClient: .init(log: { events.value.append($0) }),
            items: [.makeForTest(items: inputItems)]
        )
        let expected: [AnalyticsEvent] = [AnalyticsEvent(
            name: "housework",
            parameters: [
                "action": "complete",
                "step": "board",
                "executor_type": "self",
                "effort": "normal",
                "result": "failure",
            ],
            numericParameters: ["item_count": 2]
        )]

        // Act

        await #expect(throws: WriteError.self) {
            try await store.completeBulk(
                targets: inputItems,
                reporter: inputAccount,
                cohabitantId: inputCohabitantId,
                step: .board
            )
        }

        // Assert

        #expect(events.value == expected)
    }

    @Test("対象が空なら、関数を呼ばずAnalyticsも送らない")
    func completeBulk_emptyTargets_doesNothing() async throws {
        // Arrange

        let store = HouseworkListStore(
            houseworkCommandClient: .init(complete: { _, _ in Issue.record("呼ばない") }),
            analyticsClient: .init(log: { _ in Issue.record("送らない") })
        )

        // Act

        try await store.completeBulk(
            targets: [],
            reporter: inputAccount,
            cohabitantId: inputCohabitantId,
            step: .board
        )
    }

}

extension HouseworkListStoreBulkTest.RemoveBulkCase {

    @Test("まとめてやらないにすると、1回の関数の呼び出しで全件を送り、件数を付けてAnalyticsを1回送る")
    func removeBulk_callsOnce() async throws {
        // Arrange

        let registeredItem = HouseworkItem.makeForBulkTest(id: 1, state: .incomplete)
        let unregisteredItem = HouseworkItem.makeForBulkTest(id: 2, state: .incomplete)
        let calls = TestBox<[[HouseworkSkipCommand]]>(value: [])
        let events = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(skip: { commands, _ in calls.value.append(commands) }),
            analyticsClient: .init(log: { events.value.append($0) }),
            items: [.makeForTest(items: [registeredItem])]
        )
        let expected = BulkResult(
            calls: [[
                HouseworkSkipCommand(item: registeredItem, isRegistered: true),
                HouseworkSkipCommand(item: unregisteredItem, isRegistered: false),
            ]],
            events: [AnalyticsEvent(
                name: "housework",
                parameters: [
                    "action": "delete",
                    "step": "board",
                    "result": "success",
                ],
                numericParameters: ["item_count": 2]
            )]
        )

        // Act

        try await store.removeBulk(
            targets: [registeredItem, unregisteredItem],
            cohabitantId: inputCohabitantId,
            step: .board
        )

        // Assert

        let actual = BulkResult(calls: calls.value, events: events.value)
        #expect(actual == expected)
    }

}

extension HouseworkListStoreBulkTest.ReturnToIncompleteBulkCase {

    @Test("まとめて未完了に戻すと、登録済みの家事だけを1回の関数の呼び出しで送り、件数を付けてAnalyticsを1回送る")
    func returnToIncompleteBulk_callsOnceWithRegisteredItems() async throws {
        // Arrange

        let inputItems = [
            HouseworkItem.makeForBulkTest(id: 1, state: .completed, executorId: inputAccount.id),
            HouseworkItem.makeForBulkTest(id: 2, state: .completed, executorId: inputAccount.id),
        ]
        // 一覧に無い（テンプレートから出している）家事は、もともと未完了なので送らない
        let unregisteredItem = HouseworkItem.makeForBulkTest(id: 3, state: .incomplete)
        let calls = TestBox<[[String]]>(value: [])
        let events = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(returnToIncomplete: { houseworkIds, _ in calls.value.append(houseworkIds) }),
            analyticsClient: .init(log: { events.value.append($0) }),
            items: [.makeForTest(items: inputItems)]
        )
        let expected = BulkResult(
            calls: [inputItems.map(\.id)],
            events: [AnalyticsEvent(
                name: "housework",
                parameters: [
                    "action": "return_incomplete",
                    "step": "board",
                    "result": "success",
                ],
                numericParameters: ["item_count": 2]
            )]
        )

        // Act

        try await store.returnToIncompleteBulk(
            targets: inputItems + [unregisteredItem],
            cohabitantId: inputCohabitantId,
            step: .board
        )

        // Assert

        let actual = BulkResult(calls: calls.value, events: events.value)
        #expect(actual == expected)
    }

}

extension HouseworkListStoreBulkTest.SendThanksBulkCase {

    @Test("まだ伝えていない完了済みの家事だけを1回の関数の呼び出しでコメントなしで送り、記録した件数を付けてAnalyticsを送る")
    func sendThanksBulk_callsOnceWithThankableItems() async throws {
        // Arrange

        let thankableItem = HouseworkItem.makeForBulkTest(id: 1, state: .completed, executorId: "partner")
        // 同居人が未完了に戻していた（画面の表示がリスナーに追いつく前に選んだ）家事
        let returnedItem = HouseworkItem.makeForBulkTest(id: 2, state: .completed, executorId: "partner")
        let sentItem = HouseworkItem.makeForBulkTest(
            id: 3,
            state: .completed,
            executorId: "partner",
            thanks: [inputAccount.id: .init(comment: "ありがとう", sentAt: inputIndexedDate)]
        )
        let incompleteItem = HouseworkItem.makeForBulkTest(id: 4, state: .incomplete)
        let calls = TestBox<[ThanksCall]>(value: [])
        let events = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(sendThanks: { houseworkIds, comment, _ in
                calls.value.append(.init(houseworkIds: houseworkIds, comment: comment))
                return [.recorded, .skipped]
            }),
            analyticsClient: .init(log: { events.value.append($0) }),
            items: [.makeForTest(items: [thankableItem, returnedItem, sentItem, incompleteItem])]
        )
        let expected = BulkThanksResult(
            calls: [.init(houseworkIds: [thankableItem.id, returnedItem.id], comment: nil)],
            events: [AnalyticsEvent(
                name: "housework",
                parameters: [
                    "action": "send_thanks",
                    "step": "thanks",
                    "result": "success",
                ],
                numericParameters: ["item_count": 1]
            )],
            isRecorded: true
        )

        // Act

        let isRecorded = try await store.sendThanksBulk(
            targets: [thankableItem, returnedItem, sentItem, incompleteItem],
            sender: inputAccount,
            cohabitantId: inputCohabitantId,
            step: .thanks
        )

        // Assert

        let actual = BulkThanksResult(calls: calls.value, events: events.value, isRecorded: isRecorded)
        #expect(actual == expected)
    }

    @Test("サーバーが1件も記録しなかったら、Analyticsを送らず、記録していないとして返す")
    func sendThanksBulk_allSkipped_returnsFalse() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForBulkTest(id: 1, state: .completed, executorId: "partner")
        let store = HouseworkListStore(
            houseworkCommandClient: .init(sendThanks: { _, _, _ in [.skipped] }),
            analyticsClient: .init(log: { _ in Issue.record("送らない") }),
            items: [.makeForTest(items: [inputItem])]
        )

        // Act

        let actual = try await store.sendThanksBulk(
            targets: [inputItem],
            sender: inputAccount,
            cohabitantId: inputCohabitantId,
            step: .thanks
        )

        // Assert

        #expect(actual == false)
    }

    @Test("伝えられる家事が1件も残らなければ、関数を呼ばずAnalyticsも送らず、記録していないとして返す")
    func sendThanksBulk_noThankableItems_doesNothing() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForBulkTest(id: 1, state: .incomplete)
        let store = HouseworkListStore(
            houseworkCommandClient: .init(sendThanks: { _, _, _ in
                Issue.record("呼ばない")
                return []
            }),
            analyticsClient: .init(log: { _ in Issue.record("送らない") }),
            items: [.makeForTest(items: [inputItem])]
        )

        // Act

        let actual = try await store.sendThanksBulk(
            targets: [inputItem],
            sender: inputAccount,
            cohabitantId: inputCohabitantId,
            step: .thanks
        )

        // Assert

        #expect(actual == false)
    }

    @Test("関数の呼び出しに失敗すると、失敗のAnalyticsを件数を付けて1回だけ送ってエラーを投げる")
    func sendThanksBulk_failure_logsOnce() async {
        // Arrange

        let inputItems = [
            HouseworkItem.makeForBulkTest(id: 1, state: .completed, executorId: "partner"),
            HouseworkItem.makeForBulkTest(id: 2, state: .completed, executorId: "partner"),
        ]
        let events = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(sendThanks: { _, _, _ in throw WriteError() }),
            analyticsClient: .init(log: { events.value.append($0) }),
            items: [.makeForTest(items: inputItems)]
        )
        let expected: [AnalyticsEvent] = [AnalyticsEvent(
            name: "housework",
            parameters: [
                "action": "send_thanks",
                "step": "thanks",
                "result": "failure",
            ],
            numericParameters: ["item_count": 2]
        )]

        // Act

        await #expect(throws: WriteError.self) {
            try await store.sendThanksBulk(
                targets: inputItems,
                sender: inputAccount,
                cohabitantId: inputCohabitantId,
                step: .thanks
            )
        }

        // Assert

        #expect(events.value == expected)
    }

}
