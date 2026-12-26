//
//  HouseworkClientRuleTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `HouseworkClient`の書き込みが、homete_backendのセキュリティルールで拒否されるケース
    @MainActor
    struct HouseworkClientRuleTests {

        private let client = HouseworkClient.liveValue

        @Test("グループに入っていないユーザーが家事を書くと拒否され、サーバーには残らない")
        func outsiderCannotWriteItem() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.outsider)
            let item = HouseworkItem.makeForTest(id: "laundry", indexedDate: EmulatorFixture.today)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.insertOrUpdateItem(item, group.cohabitantId)
            }

            // Assert

            #expect(firestoreErrorCode(of: error) == .permissionDenied)
            #expect(try await group.firestoreEmulator.document(at: group.houseworkPath(item.id)) == nil)
        }

        @Test("グループに入っていないユーザーが家事を読むと拒否される")
        func outsiderCannotFetchItems() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.firestoreEmulator.write([
                group.houseworkDocument(.makeForTest(id: "laundry", indexedDate: EmulatorFixture.today)),
            ])
            try await group.signIn(as: group.outsider)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.fetchItems(group.cohabitantId, EmulatorFixture.today, EmulatorFixture.today)
            }

            // Assert

            #expect(firestoreErrorCode(of: error) == .permissionDenied)
        }

        @Test("メモの本文が上限（20000文字）を超えると拒否され、メモは変わらない")
        func memoOverLimitIsRejected() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let item = HouseworkItem.makeForTest(id: "laundry", indexedDate: EmulatorFixture.today)
            try await group.signIn(as: group.own)
            try await client.insertOrUpdateItem(item, group.cohabitantId)
            let memo = HouseworkMemo(text: String(repeating: "あ", count: 20001), checklist: [])

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.updateMemo(item.id, memo, group.cohabitantId)
            }

            // Assert

            #expect(firestoreErrorCode(of: error) == .permissionDenied)
            #expect(try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId) == [item])
        }

        @Test("画像の参照が上限（10枚）を超える家事は作れない")
        func imagesOverLimitAreRejected() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let images = (1 ... 11).map {
                HouseworkImage(id: "\($0)", storagePath: "houseworkImages/\($0).jpg", uploaderId: group.own.id)
            }
            let item = HouseworkItem.makeForTest(id: "laundry", indexedDate: EmulatorFixture.today, images: images)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.createItems([item], group.cohabitantId)
            }

            // Assert

            #expect(firestoreErrorCode(of: error) == .permissionDenied)
            #expect(try await group.firestoreEmulator.document(at: group.houseworkPath(item.id)) == nil)
        }

    }

}
