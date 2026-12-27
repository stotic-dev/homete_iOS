//
//  HouseworkClientRequestReadTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// homete_backendの関数が書いたお願い（`request`）を、`HouseworkClient`で読む・消さない（ADR-0087）
    @MainActor
    struct HouseworkClientRequestReadTests {

        private let client = HouseworkClient.liveValue

        @Test("関数が書いたお願いを、お願いし直した人・最初にお願いした人も含めて読む")
        func readsRequestWrittenByFunctions() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let request = HouseworkRequest(
                requesteeId: group.own.id,
                requesterId: group.partner.id,
                requestedAt: EmulatorFixture.now,
                originalRequesterId: group.own.id
            )
            let item = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                createdAt: EmulatorFixture.now,
                request: request
            )
            // 関数（Admin SDK）が書いたことに見立てて、ルールを通さずに書く
            try await group.firestoreEmulator.write([.init(path: group.houseworkPath(item.id), encoding: item)])
            try await group.signIn(as: group.own)

            // Act

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)

            // Assert

            #expect(actual == [item])
        }

        @Test("手元の記録にお願いが無いまま家事を書き換えても、関数が書いたお願いは残る")
        func insertOrUpdateItemKeepsRequest() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let request = HouseworkRequest(
                requesteeId: group.partner.id,
                requesterId: group.own.id,
                requestedAt: EmulatorFixture.now
            )
            let requested = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                request: request
            )
            try await group.firestoreEmulator.write([.init(
                path: group.houseworkPath(requested.id),
                encoding: requested
            )])
            try await group.signIn(as: group.own)

            // Act

            try await client.insertOrUpdateItem(
                .makeForTest(id: "laundry", indexedDate: EmulatorFixture.today, title: "洗濯", state: .notTodo),
                group.cohabitantId
            )

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                state: .notTodo,
                request: request
            )
            #expect(actual == [expected])
        }

    }

}
