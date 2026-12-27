//
//  HouseworkListStoreRequestTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

@MainActor
struct HouseworkListStoreRequestTest {

    private let inputCohabitantId = "cohabitantId"
    private let requestedAt = Date(timeIntervalSince1970: 1_767_236_400)

    @Test("一覧にある家事をお願いすると、登録済みとしてお願いの関数を呼び、お願いしたAnalyticsを送る")
    func request_registeredItem() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: 1, state: .incomplete)
        let calls = TestBox<[RequestCall]>(value: [])
        let logged = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(request: { commands, requesteeId, cohabitantId in
                calls.value.append(.init(commands: commands, requesteeId: requesteeId, cohabitantId: cohabitantId))
            }),
            analyticsClient: .init(log: { logged.value.append($0) }),
            items: [.makeForTest(items: [inputItem])]
        )
        let expected = RequestResult(
            calls: [.init(
                commands: [.init(item: inputItem, isRegistered: true)],
                requesteeId: "partner",
                cohabitantId: inputCohabitantId
            )],
            events: [AnalyticsEvent(
                name: "housework_request",
                parameters: [
                    "action": "request",
                    "step": "detail",
                    "role": "requester",
                    "has_message": "false",
                    "result": "success",
                ]
            )]
        )

        // Act

        try await store.request(
            targets: [inputItem],
            requesteeId: "partner",
            operatorId: "own",
            cohabitantId: inputCohabitantId,
            step: .detail
        )

        // Assert

        #expect(RequestResult(calls: calls.value, events: logged.value) == expected)
    }

    @Test("登録したばかりの家事は、一覧に無くても登録済みとして送る")
    func request_justRegistered_sendsAsRegistered() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: 1, state: .incomplete)
        let calls = TestBox<[RequestCall]>(value: [])
        let store = HouseworkListStore(houseworkCommandClient: .init(request: { commands, requesteeId, cohabitantId in
            calls.value.append(.init(commands: commands, requesteeId: requesteeId, cohabitantId: cohabitantId))
        }))
        let expected = [RequestCall(
            commands: [.init(item: inputItem, isRegistered: true)],
            requesteeId: "partner",
            cohabitantId: inputCohabitantId
        )]

        // Act

        try await store.request(
            targets: [inputItem],
            requesteeId: "partner",
            operatorId: "own",
            cohabitantId: inputCohabitantId,
            step: .register,
            justRegistered: true
        )

        // Assert

        #expect(calls.value == expected)
    }

    @Test("お願いされた人がほかの人へまとめてお願いし直すと、件数を付けて、お願いされた人のお願いし直しとして送る")
    func request_reassignByRequestee() async throws {
        // Arrange

        let request = HouseworkRequest(requesteeId: "own", requesterId: "partner", requestedAt: requestedAt)
        let firstItem = HouseworkItem.makeForTest(id: 1, state: .incomplete, request: request)
        let secondItem = HouseworkItem.makeForTest(id: 2, state: .incomplete, request: request)
        let logged = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            analyticsClient: .init(log: { logged.value.append($0) }),
            items: [.makeForTest(items: [firstItem, secondItem])]
        )
        let expected = [AnalyticsEvent(
            name: "housework_request",
            parameters: [
                "action": "reassign",
                "step": "board",
                "role": "requestee",
                "has_message": "false",
                "result": "success",
            ],
            numericParameters: ["item_count": 2]
        )]

        // Act

        try await store.request(
            targets: [firstItem, secondItem],
            requesteeId: "child",
            operatorId: "own",
            cohabitantId: inputCohabitantId,
            step: .board
        )

        // Assert

        #expect(logged.value == expected)
    }

    @Test("お願いの関数が失敗したら、失敗のAnalyticsを送ってエラーを投げる")
    func request_failed_throws() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: 1, state: .incomplete)
        let logged = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(request: { _, _, _ in throw DomainError.houseworkChangedByOther }),
            analyticsClient: .init(log: { logged.value.append($0) }),
            items: [.makeForTest(items: [inputItem])]
        )

        // Act

        let thrown = await #expect(throws: DomainError.self) {
            try await store.request(
                targets: [inputItem],
                requesteeId: "partner",
                operatorId: "own",
                cohabitantId: inputCohabitantId,
                step: .detail
            )
        }

        // Assert

        let actual = RequestFailure(error: thrown, events: logged.value)
        #expect(actual == RequestFailure(
            error: .houseworkChangedByOther,
            events: [AnalyticsEvent(
                name: "housework_request",
                parameters: [
                    "action": "request",
                    "step": "detail",
                    "role": "requester",
                    "has_message": "false",
                    "result": "failure",
                ]
            )]
        ))
    }

    @Test("お願いした人が取り下げると、お願い中の家事だけを送り、取り下げのAnalyticsを送る")
    func withdrawRequest_sendsOnlyRequestedItems() async throws {
        // Arrange

        let requestedItem = HouseworkItem.makeForTest(
            id: 1,
            state: .incomplete,
            request: .init(requesteeId: "partner", requesterId: "own", requestedAt: requestedAt)
        )
        let notRequestedItem = HouseworkItem.makeForTest(id: 2, state: .incomplete)
        let calls = TestBox<[WithdrawCall]>(value: [])
        let logged = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(withdrawRequest: { houseworkIds, cohabitantId in
                calls.value.append(.init(houseworkIds: houseworkIds, cohabitantId: cohabitantId))
            }),
            analyticsClient: .init(log: { logged.value.append($0) }),
            items: [.makeForTest(items: [requestedItem, notRequestedItem])]
        )
        let expected = WithdrawResult(
            calls: [.init(houseworkIds: ["id1"], cohabitantId: inputCohabitantId)],
            events: [AnalyticsEvent(
                name: "housework_request",
                parameters: [
                    "action": "withdraw",
                    "step": "detail",
                    "role": "requester",
                    "result": "success",
                ]
            )]
        )

        // Act

        try await store.withdrawRequest(
            targets: [requestedItem, notRequestedItem],
            operatorId: "own",
            cohabitantId: inputCohabitantId,
            step: .detail
        )

        // Assert

        #expect(WithdrawResult(calls: calls.value, events: logged.value) == expected)
    }

    @Test("同居人が先に取り下げていて、お願い中の家事が無ければ、関数を呼ばない")
    func withdrawRequest_noRequestedItem_doesNotCall() async throws {
        // Arrange

        let staleItem = HouseworkItem.makeForTest(
            id: 1,
            state: .incomplete,
            request: .init(requesteeId: "partner", requesterId: "own", requestedAt: requestedAt)
        )
        let latestItem = HouseworkItem.makeForTest(id: 1, state: .incomplete)
        let calls = TestBox<[WithdrawCall]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(withdrawRequest: { houseworkIds, cohabitantId in
                calls.value.append(.init(houseworkIds: houseworkIds, cohabitantId: cohabitantId))
            }),
            items: [.makeForTest(items: [latestItem])]
        )

        // Act

        try await store.withdrawRequest(
            targets: [staleItem],
            operatorId: "own",
            cohabitantId: inputCohabitantId,
            step: .detail
        )

        // Assert

        #expect(calls.value == [])
    }

}

// MARK: - Helper

private extension HouseworkListStoreRequestTest {

    struct RequestCall: Equatable {

        let commands: [HouseworkRequestCommand]
        let requesteeId: String
        let cohabitantId: String

    }

    struct RequestResult: Equatable {

        let calls: [RequestCall]
        let events: [AnalyticsEvent]

    }

    struct RequestFailure: Equatable {

        let error: DomainError?
        let events: [AnalyticsEvent]

    }

    struct WithdrawCall: Equatable {

        let houseworkIds: [String]
        let cohabitantId: String

    }

    struct WithdrawResult: Equatable {

        let calls: [WithdrawCall]
        let events: [AnalyticsEvent]

    }

}
