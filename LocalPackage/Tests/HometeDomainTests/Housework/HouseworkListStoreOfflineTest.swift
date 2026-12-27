//
//  HouseworkListStoreOfflineTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

@MainActor
struct HouseworkListStoreOfflineTest {

    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitantId")
    private let incompleteItem = HouseworkItem.makeForTest(
        id: 1,
        indexedDate: .previewDate(year: 2026, month: 1, day: 1),
        point: 10
    )
    private let completedItem = HouseworkItem.makeForTest(
        id: 2,
        indexedDate: .previewDate(year: 2026, month: 1, day: 1),
        point: 10,
        state: .completed,
        executorId: "partner"
    )
    /// 同居人にお願いしている、未完了の家事
    private let requestedItem = HouseworkItem.makeForTest(
        id: 3,
        indexedDate: .previewDate(year: 2026, month: 1, day: 1),
        point: 10,
        request: .init(
            requesteeId: "partner",
            requesterId: "own",
            requestedAt: .previewDate(year: 2026, month: 1, day: 1)
        )
    )

    @Test(
        "オフラインと分かっていれば、関数を呼ばず、Analyticsも送らず、一覧も変えずにオフラインのエラーを投げる",
        arguments: OfflineCheckedOperation.allCases
    )
    func offline_doesNotCall(operation: OfflineCheckedOperation) async {
        // Arrange

        let calls = TestBox<[String]>(value: [])
        let logged = TestBox<[AnalyticsEvent]>(value: [])
        let storedItems = [DailyHouseworkList(
            items: [incompleteItem, completedItem, requestedItem],
            metaData: .init(indexedDate: incompleteItem.indexedDate)
        )]
        let store = HouseworkListStore(
            houseworkCommandClient: recordingCommandClient(calls),
            networkStatusClient: .init(isOnline: { false }),
            analyticsClient: .init(log: { logged.value.append($0) }),
            items: storedItems
        )
        let expected = OfflineResult(
            error: .offline,
            calls: [],
            events: [],
            items: StoredAllHouseworkList(value: storedItems)
        )

        // Act

        let error = await run(operation, on: store)

        // Assert

        #expect(OfflineResult(error: error, calls: calls.value, events: logged.value, items: store.items) == expected)
    }

    @Test("オンラインなら、関数を呼ぶ", arguments: OfflineCheckedOperation.allCases)
    func online_calls(operation: OfflineCheckedOperation) async {
        // Arrange

        let calls = TestBox<[String]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: recordingCommandClient(calls),
            networkStatusClient: .init(isOnline: { true }),
            items: [DailyHouseworkList(
                items: [incompleteItem, completedItem, requestedItem],
                metaData: .init(indexedDate: incompleteItem.indexedDate)
            )]
        )

        // Act

        let error = await run(operation, on: store)

        // Assert

        #expect(CallResult(error: error, calls: calls.value) == .init(error: nil, calls: [operation.functionName]))
    }

}

/// オフラインかどうかを確かめる、Storeの家事の状態を変える入口
enum OfflineCheckedOperation: CaseIterable {

    case complete
    case redo
    case addHelpers
    case sendThanks
    case returnToIncomplete
    case remove
    case completeBulk
    case removeBulk
    case returnToIncompleteBulk
    case sendThanksBulk
    case request
    case withdrawRequest

    /// 呼ぶはずのバックエンドの関数
    var functionName: String {
        switch self {
        case .complete, .completeBulk:
            "complete"

        case .redo:
            "redo"

        case .addHelpers:
            "addHelpers"

        case .sendThanks, .sendThanksBulk:
            "sendThanks"

        case .returnToIncomplete, .returnToIncompleteBulk:
            "returnToIncomplete"

        case .remove, .removeBulk:
            "skip"

        case .request:
            "request"

        case .withdrawRequest:
            "withdrawRequest"
        }
    }

}

private extension HouseworkListStoreOfflineTest {

    func recordingCommandClient(_ calls: TestBox<[String]>) -> HouseworkCommandClient {
        .init(
            complete: { commands, _ in
                calls.value.append("complete")
                return commands.map { .init(houseworkId: $0.item.id, executors: []) }
            },
            sendThanks: { houseworkIds, _, _ in
                calls.value.append("sendThanks")
                return houseworkIds.map { _ in .recorded }
            },
            redo: { _, _ in calls.value.append("redo") },
            addHelpers: { _, _, _ in
                calls.value.append("addHelpers")
                return []
            },
            returnToIncomplete: { _, _ in calls.value.append("returnToIncomplete") },
            skip: { _, _ in calls.value.append("skip") },
            request: { _, _, _ in calls.value.append("request") },
            withdrawRequest: { _, _ in calls.value.append("withdrawRequest") }
        )
    }

    /// 操作を実行し、投げたエラーを返す
    func run(_ operation: OfflineCheckedOperation, on store: HouseworkListStore) async -> DomainError? {
        do {
            try await perform(operation, on: store)
            return nil
        } catch {
            return DomainError.make(error)
        }
    }

    // 操作ごとに呼び方を並べた表なので、長さは分けずにまとめる
    // swiftlint:disable:next function_body_length cyclomatic_complexity
    func perform(_ operation: OfflineCheckedOperation, on store: HouseworkListStore) async throws {
        switch operation {
        case .complete:
            try await store.complete(
                target: incompleteItem,
                reporter: account,
                executors: nil,
                effort: .normal,
                comment: "",
                cohabitantId: "cohabitantId",
                isRegistered: true,
                step: .board
            )

        case .redo:
            try await store.redo(
                target: completedItem,
                reporter: account,
                cohabitantId: "cohabitantId",
                step: .board
            )

        case .addHelpers:
            try await store.addHelpers(
                target: completedItem,
                executors: [.init(userId: "partner", percentage: 50), .init(userId: "own", percentage: 50)],
                cohabitantId: "cohabitantId",
                step: .board
            )

        case .sendThanks:
            try await store.sendThanks(
                target: completedItem,
                sender: account,
                comment: "ありがとう",
                cohabitantId: "cohabitantId",
                step: .board
            )

        case .returnToIncomplete:
            try await store.returnToIncomplete(target: completedItem, cohabitantId: "cohabitantId", step: .board)

        case .remove:
            try await store.remove(
                target: incompleteItem,
                cohabitantId: "cohabitantId",
                isRegistered: true,
                step: .board
            )

        case .completeBulk:
            try await store.completeBulk(
                targets: [incompleteItem],
                reporter: account,
                cohabitantId: "cohabitantId",
                step: .board
            )

        case .removeBulk:
            try await store.removeBulk(targets: [incompleteItem], cohabitantId: "cohabitantId", step: .board)

        case .returnToIncompleteBulk:
            try await store.returnToIncompleteBulk(
                targets: [completedItem],
                cohabitantId: "cohabitantId",
                step: .board
            )

        case .sendThanksBulk:
            try await store.sendThanksBulk(
                targets: [completedItem],
                sender: account,
                cohabitantId: "cohabitantId",
                step: .board
            )

        case .request:
            try await store.request(
                targets: [incompleteItem],
                requesteeId: "partner",
                operatorId: "own",
                cohabitantId: "cohabitantId",
                step: .board
            )

        case .withdrawRequest:
            try await store.withdrawRequest(
                targets: [requestedItem],
                operatorId: "own",
                cohabitantId: "cohabitantId",
                step: .board
            )
        }
    }

}

private struct OfflineResult: Equatable {

    let error: DomainError?
    let calls: [String]
    let events: [AnalyticsEvent]
    let items: StoredAllHouseworkList

}

private struct CallResult: Equatable {

    let error: DomainError?
    let calls: [String]

}
