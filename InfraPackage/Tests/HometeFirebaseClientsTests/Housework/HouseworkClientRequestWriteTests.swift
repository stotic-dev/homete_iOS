//
//  HouseworkClientRequestWriteTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `HouseworkClient`で、お願い（`request`）を書く・書かない書き込み（ADR-0087）
    @MainActor
    struct HouseworkClientRequestWriteTests {

        private let client = HouseworkClient.liveValue

        @Test("お願いも書く指定で家事を作ると、お願い付きで保存される（テンプレートの家事をまわした先）")
        func insertOrUpdateItemsWithRequestCreatesRequest() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let item = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                createdAt: EmulatorFixture.now,
                request: .init(
                    requesteeId: group.partner.id,
                    requesterId: group.own.id,
                    requestedAt: EmulatorFixture.now
                )
            )

            // Act

            try await client.insertOrUpdateItems([item], group.cohabitantId, true)

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            #expect(actual == [item])
        }

        @Test("お願いも書く指定で、お願いの無い家事として書き換えると、お願いが消える（テンプレートの家事をまわした元の日の記録）")
        func insertOrUpdateItemsWithRequestRemovesRequest() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let requested = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                request: .init(
                    requesteeId: group.partner.id,
                    requesterId: group.own.id,
                    requestedAt: EmulatorFixture.now
                )
            )
            try await client.insertOrUpdateItems([requested], group.cohabitantId, true)
            let record = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                state: .notTodo,
                postponedTo: .init(value: EmulatorFixture.today.addingTimeInterval(86400))
            )

            // Act

            try await client.insertOrUpdateItems([record], group.cohabitantId, true)

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            #expect(actual == [record])
        }

        @Test("お願いを書かない指定で書き換えると、手元の記録にお願いが無くても、サーバーのお願いは残る")
        func insertOrUpdateItemsWithoutRequestKeepsRequest() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let request = HouseworkRequest(
                requesteeId: group.partner.id,
                requesterId: group.own.id,
                requestedAt: EmulatorFixture.now
            )
            try await client.insertOrUpdateItems(
                [.makeForTest(id: "laundry", indexedDate: EmulatorFixture.today, title: "洗濯", request: request)],
                group.cohabitantId,
                true
            )

            // Act

            try await client.insertOrUpdateItems(
                [.makeForTest(id: "laundry", indexedDate: EmulatorFixture.today, title: "洗濯", point: 20)],
                group.cohabitantId,
                false
            )

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                point: 20,
                request: request
            )
            #expect(actual == [expected])
        }

        @Test("同居人でない人へのお願いを付けて家事を作ると、ルールで拒否される")
        func insertOrUpdateItemsWithRequestToOutsiderIsRejected() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let item = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                request: .init(
                    requesteeId: group.outsider.id,
                    requesterId: group.own.id,
                    requestedAt: EmulatorFixture.now
                )
            )

            // Act & Assert

            await #expect(throws: (any Error).self) {
                try await client.insertOrUpdateItems([item], group.cohabitantId, true)
            }
        }

    }

}
