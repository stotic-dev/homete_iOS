//
//  HouseworkCommandClientRequestTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `HouseworkCommandClient`のお願いする・お願いし直す・取り下げる（`requesthouseworks`・`withdrawhouseworkrequests`。ADR-0087）
    @MainActor
    struct HouseworkCommandClientRequestTests {

        private let client = HouseworkCommandClient.liveValue

        @Test("登録済みの家事をお願いすると、お願いした人・お願いされた人・お願いした日時が書かれる")
        func requestRegisteredHousework() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.firestoreEmulator.write([group.houseworkDocument(laundry())])
            try await group.signIn(as: group.own)
            let calledAt = Date.now

            // Act

            try await client.request([.init(item: laundry(), isRegistered: true)], group.partner.id, group.cohabitantId)

            // Assert

            let stored = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = try laundry(
                request: .init(
                    requesteeId: group.partner.id,
                    requesterId: group.own.id,
                    requestedAt: requireServerTime(stored.first?.request?.requestedAt, calledAt: calledAt)
                )
            )
            #expect(stored == [expected])
        }

        @Test("まだ登録されていない家事をお願いすると、その内容で家事が作られ、お願いが書かれる")
        func requestUnregisteredHousework() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let item = HouseworkItem.makeForTest(
                id: "dishes",
                indexedDate: EmulatorFixture.today,
                title: "皿洗い",
                point: 10
            )
            let calledAt = Date.now

            // Act

            try await client.request([.init(item: item, isRegistered: false)], group.partner.id, group.cohabitantId)

            // Assert

            let stored = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = try HouseworkItem.makeForTest(
                id: "dishes",
                indexedDate: EmulatorFixture.today,
                title: "皿洗い",
                point: 10,
                createdAt: requireServerTime(stored.first?.createdAt, calledAt: calledAt),
                request: .init(
                    requesteeId: group.partner.id,
                    requesterId: group.own.id,
                    requestedAt: requireServerTime(stored.first?.request?.requestedAt, calledAt: calledAt)
                )
            )
            #expect(stored == [expected])
        }

        @Test("同居人からお願いされた家事をその同居人にお願いし直すと、最初にお願いした人を残したまま書き換わる")
        func reassignKeepsOriginalRequester() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let requested = laundry(
                request: .init(
                    requesteeId: group.own.id,
                    requesterId: group.partner.id,
                    requestedAt: EmulatorFixture.now
                )
            )
            try await group.firestoreEmulator.write([group.houseworkDocument(requested)])
            try await group.signIn(as: group.own)
            let calledAt = Date.now

            // Act

            try await client.request([.init(item: requested, isRegistered: true)], group.partner.id, group.cohabitantId)

            // Assert

            let stored = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = try laundry(
                request: .init(
                    requesteeId: group.partner.id,
                    requesterId: group.own.id,
                    requestedAt: requireServerTime(stored.first?.request?.requestedAt, calledAt: calledAt),
                    originalRequesterId: group.partner.id
                )
            )
            #expect(stored == [expected])
        }

        @Test("お願いを取り下げると、家事からお願いが消える")
        func withdrawRemovesRequest() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let requested = laundry(
                request: .init(
                    requesteeId: group.partner.id,
                    requesterId: group.own.id,
                    requestedAt: EmulatorFixture.now
                )
            )
            try await group.firestoreEmulator.write([group.houseworkDocument(requested)])
            try await group.signIn(as: group.own)

            // Act

            try await client.withdrawRequest(["laundry"], group.cohabitantId)

            // Assert

            #expect(try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId) == [laundry()])
        }

        @Test("完了した家事をお願いすると、同居人が先に変えたとして失敗し、家事は変わらない")
        func requestCompletedHouseworkFails() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let completed = laundry(
                state: .completed,
                executors: [.init(userId: group.partner.id, percentage: 100, point: 10)]
            )
            try await group.firestoreEmulator.write([group.houseworkDocument(completed)])
            try await group.signIn(as: group.own)

            // Act & Assert

            await #expect(throws: DomainError.houseworkChangedByOther) {
                try await client.request(
                    [.init(item: laundry(), isRegistered: true)],
                    group.partner.id,
                    group.cohabitantId
                )
            }
            #expect(try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId) == [completed])
        }

        @Test("同居人でない人にお願いすると失敗し、家事は変わらない")
        func requestToOutsiderFails() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.firestoreEmulator.write([group.houseworkDocument(laundry())])
            try await group.signIn(as: group.own)

            // Act & Assert

            await #expect(throws: (any Error).self) {
                try await client.request(
                    [.init(item: laundry(), isRegistered: true)],
                    group.outsider.id,
                    group.cohabitantId
                )
            }
            #expect(try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId) == [laundry()])
        }

    }

}

private extension FirebaseClientsEmulatorTests.HouseworkCommandClientRequestTests {

    /// 今日の洗濯（10ポイント）
    func laundry(
        state: HouseworkState = .incomplete,
        executors: [HouseworkExecutor] = [],
        request: HouseworkRequest? = nil
    ) -> HouseworkItem {
        .makeForTest(
            id: "laundry",
            indexedDate: EmulatorFixture.today,
            title: "洗濯",
            point: 10,
            state: state,
            executors: executors,
            createdAt: EmulatorFixture.now,
            request: request
        )
    }

}
