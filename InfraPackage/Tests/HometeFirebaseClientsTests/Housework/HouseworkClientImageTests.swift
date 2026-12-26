//
//  HouseworkClientImageTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `HouseworkClient`の画像の参照の読み書き
    @MainActor
    struct HouseworkClientImageTests {

        private let client = HouseworkClient.liveValue

        @Test("画像を添えて家事を作ると、画像の参照も保存される")
        func createItemsStoresImages() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let item = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                images: [Self.image("1", uploaderId: group.own.id)]
            )

            // Act

            try await client.createItems([item], group.cohabitantId)

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            #expect(actual == [item])
        }

        @Test("画像を足すと、同居人が先に足した画像の後ろに追記される")
        func addImagesAppendsToExistingImages() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let partnerImage = Self.image("1", uploaderId: group.partner.id)
            let ownImage = Self.image("2", uploaderId: group.own.id)
            try await group.signIn(as: group.own)
            try await client.createItems(
                [.makeForTest(id: "laundry", indexedDate: EmulatorFixture.today, images: [partnerImage])],
                group.cohabitantId
            )

            // Act

            try await client.addImages("laundry", [ownImage], group.cohabitantId)

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                images: [partnerImage, ownImage]
            )
            #expect(actual == [expected])
        }

        @Test("画像を1つ取り除くと、ほかの画像は残る")
        func removeImageKeepsOtherImages() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let first = Self.image("1", uploaderId: group.own.id)
            let second = Self.image("2", uploaderId: group.partner.id)
            try await group.signIn(as: group.own)
            try await client.createItems(
                [.makeForTest(id: "laundry", indexedDate: EmulatorFixture.today, images: [first, second])],
                group.cohabitantId
            )

            // Act

            try await client.removeImage("laundry", first, group.cohabitantId)

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                images: [second]
            )
            #expect(actual == [expected])
        }

        @Test("まだ無い家事に画像を添えると、画像の参照つきの家事がそのまま作られる")
        func createItemOrAddImagesCreatesMissingItem() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let image = Self.image("1", uploaderId: group.own.id)
            try await group.signIn(as: group.own)

            // Act

            // 呼び出し側（HouseworkImageUseCase）は、画像を足した後の家事を渡す
            try await client.createItemOrAddImages(
                .makeForTest(id: "laundry", indexedDate: EmulatorFixture.today, title: "洗濯", images: [image]),
                [image],
                group.cohabitantId
            )

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                images: [image]
            )
            #expect(actual == [expected])
        }

        @Test("同居人が先に作っていた家事に画像を添えると、同居人の内容のまま画像だけが足される")
        func createItemOrAddImagesKeepsExistingItem() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let image = Self.image("1", uploaderId: group.own.id)
            try await group.signIn(as: group.partner)
            try await client.insertOrUpdateItem(
                .makeForTest(
                    id: "laundry",
                    indexedDate: EmulatorFixture.today,
                    title: "洗濯",
                    state: .completed,
                    executorId: group.partner.id,
                    executedAt: EmulatorFixture.now
                ),
                group.cohabitantId
            )
            try await group.signIn(as: group.own)

            // Act

            // 手元では未完了のまま（同居人の完了をまだ受け取っていない）
            try await client.createItemOrAddImages(
                .makeForTest(id: "laundry", indexedDate: EmulatorFixture.today, title: "洗濯", images: [image]),
                [image],
                group.cohabitantId
            )

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                state: .completed,
                executorId: group.partner.id,
                executedAt: EmulatorFixture.now,
                images: [image]
            )
            #expect(actual == [expected])
        }

        private static func image(_ id: String, uploaderId: String) -> HouseworkImage {
            .init(id: id, storagePath: "houseworkImages/\(id).jpg", uploaderId: uploaderId)
        }

    }

}
