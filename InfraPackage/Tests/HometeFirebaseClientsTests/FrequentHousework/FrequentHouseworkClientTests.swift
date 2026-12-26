//
//  FrequentHouseworkClientTests.swift
//  InfraPackage
//

import FirebaseFirestore
import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `FrequentHouseworkClient`
    @MainActor
    struct FrequentHouseworkClientTests {

        private let client = FrequentHouseworkClient.liveValue

        @Test("いつもの家事をまとめて書くと、購読に書いたとおりの一覧が届く")
        func upsertItemsIsDeliveredToListener() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let listenerId = UUID().uuidString
            try await group.signIn(as: group.own)
            let recorder = await StreamRecorder(client.addItemsSnapshotListener(listenerId, group.cohabitantId)) {
                await client.removeListener(listenerId)
            }
            defer { recorder.cancel() }
            await waitUntil { recorder.last != nil }
            let items = [
                Self.item("dishes", sortOrder: 0, categoryId: "kitchen"),
                Self.item("laundry", sortOrder: 1, categoryId: nil),
            ]

            // Act

            try await client.upsertItems(items, group.cohabitantId)

            // Assert

            await waitUntil { recorder.last == items }
            #expect(recorder.last == items)
        }

        @Test("いつもの家事を消すと、サーバーから無くなる")
        func deleteItemRemovesDocument() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            try await client.upsertItems([Self.item("laundry", sortOrder: 0, categoryId: nil)], group.cohabitantId)

            // Act

            try await client.deleteItem("laundry", group.cohabitantId)

            // Assert

            let path = Firestore.firestore()
                .frequentHouseworksRef(cohabitantId: group.cohabitantId)
                .document("laundry")
                .path
            #expect(try await group.firestoreEmulator.document(at: path) == nil)
        }

        @Test("カテゴリーを書くと、サーバーに同じ内容で保存される")
        func upsertCategoriesStoresCategories() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let category = Self.category("kitchen", name: "キッチン", sortOrder: 0)

            // Act

            try await client.upsertCategories([category], group.cohabitantId)

            // Assert

            let path = Firestore.firestore()
                .frequentHouseworkCategoriesRef(cohabitantId: group.cohabitantId)
                .document(category.id)
                .path
            let actual = try await group.firestoreEmulator.document(at: path)
            #expect(actual == EmulatorDocument(path: path, fields: [
                "id": .string("kitchen"),
                "name": .string("キッチン"),
                "sortOrder": .integer(0),
                "createdAt": .timestamp(EmulatorFixture.now),
            ]))
        }

        @Test("カテゴリーを消すと、購読に届く一覧から無くなる")
        func deleteCategoryIsDeliveredToListener() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let listenerId = UUID().uuidString
            let kitchen = Self.category("kitchen", name: "キッチン", sortOrder: 0)
            let bath = Self.category("bath", name: "お風呂", sortOrder: 1)
            try await group.signIn(as: group.own)
            try await client.upsertCategories([kitchen, bath], group.cohabitantId)
            let recorder = await StreamRecorder(client.addCategoriesSnapshotListener(listenerId, group.cohabitantId)) {
                await client.removeListener(listenerId)
            }
            defer { recorder.cancel() }
            await waitUntil { recorder.last?.count == 2 }

            // Act

            try await client.deleteCategory("kitchen", group.cohabitantId)

            // Assert

            await waitUntil { recorder.last == [bath] }
            #expect(recorder.last == [bath])
        }

        @Test("グループに入っていないユーザーがいつもの家事を書くと拒否される")
        func outsiderCannotUpsertItems() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.outsider)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.upsertItems([Self.item("laundry", sortOrder: 0, categoryId: nil)], group.cohabitantId)
            }

            // Assert

            #expect(firestoreErrorCode(of: error) == .permissionDenied)
        }

        private static func category(_ id: String, name: String, sortOrder: Int) -> FrequentHouseworkCustomCategory {
            .init(id: id, name: name, sortOrder: sortOrder, createdAt: EmulatorFixture.now)
        }

        private static func item(_ id: String, sortOrder: Int, categoryId: String?) -> FrequentHouseworkItem {
            .init(
                id: id,
                title: id,
                point: 10,
                categoryId: categoryId,
                sortOrder: sortOrder,
                createdAt: EmulatorFixture.now,
                updatedAt: EmulatorFixture.now
            )
        }

    }

}
