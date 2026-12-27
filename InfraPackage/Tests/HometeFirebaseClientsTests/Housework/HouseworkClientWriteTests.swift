//
//  HouseworkClientWriteTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `HouseworkClient`の書き込み
    @MainActor
    struct HouseworkClientWriteTests {

        private let client = HouseworkClient.liveValue

        @Test("家事を書くと、サーバーに同じ内容で保存される")
        func insertOrUpdateItemStoresItem() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let item = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                point: 10,
                createdAt: EmulatorFixture.now
            )

            // Act

            try await client.insertOrUpdateItem(item, group.cohabitantId)

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            #expect(actual == [item])
        }

        @Test("既存の家事を書き換えても、Functionsが付けた保持期限（expiredAt）は残る")
        func insertOrUpdateItemKeepsExpiredAt() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let item = HouseworkItem.makeForTest(id: "laundry", indexedDate: EmulatorFixture.today, title: "洗濯")
            try await client.insertOrUpdateItem(item, group.cohabitantId)
            let path = group.houseworkPath(item.id)
            // 作成のトリガー（sethouseworkexpiredat）が付けるまで待つ
            try await waitUntil { try await group.firestoreEmulator.document(at: path)?.fields["expiredAt"] != nil }
            let created = try await group.firestoreEmulator.document(at: path)
            let expiredAt = try #require(created?.fields["expiredAt"])

            // Act

            try await client.insertOrUpdateItem(
                HouseworkItem.makeForTest(id: "laundry", indexedDate: EmulatorFixture.today, title: "洗濯物をたたむ"),
                group.cohabitantId
            )

            // Assert

            let actual = try await group.firestoreEmulator.document(at: path)
            let renamed = HouseworkItem.makeForTest(id: "laundry", indexedDate: EmulatorFixture.today, title: "洗濯物をたたむ")
            var fields = try FirestoreValueEncoder().encodeFields(renamed)
            fields["expiredAt"] = expiredAt
            let expected = EmulatorDocument(path: path, fields: fields)
            #expect(actual == expected)
        }

        @Test("家事を消すと、サーバーから無くなる")
        func removeItemDeletesItem() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let item = HouseworkItem.makeForTest(id: "laundry", indexedDate: EmulatorFixture.today)
            try await client.insertOrUpdateItem(item, group.cohabitantId)

            // Act

            try await client.removeItem(item, group.cohabitantId)

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            #expect(actual == [])
        }

        @Test("ありがとうを書くと、同居人が先に送ったありがとうを残して自分の分が足される")
        func upsertThanksKeepsOtherSenders() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let partnerThanks = HouseworkThanks(comment: "助かった", sentAt: EmulatorFixture.now)
            let ownThanks = HouseworkThanks(comment: nil, sentAt: EmulatorFixture.now.addingTimeInterval(60))
            let item = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                thanks: [group.partner.id: partnerThanks]
            )
            try await group.signIn(as: group.own)
            try await client.insertOrUpdateItem(item, group.cohabitantId)

            // Act

            try await client.upsertThanks(item.id, group.own.id, ownThanks, group.cohabitantId)

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                thanks: [group.partner.id: partnerThanks, group.own.id: ownThanks]
            )
            #expect(actual == [expected])
        }

        @Test("ありがとうをまとめて書くと、指定した家事にだけ自分の分が足される")
        func upsertThanksBatchUpdatesOnlyGivenItems() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let thanks = HouseworkThanks(comment: "ありがとう", sentAt: EmulatorFixture.now)
            let items: [HouseworkItem] = [
                .makeForTest(id: "a", indexedDate: EmulatorFixture.today),
                .makeForTest(id: "b", indexedDate: EmulatorFixture.today),
                .makeForTest(id: "c", indexedDate: EmulatorFixture.today),
            ]
            try await group.signIn(as: group.own)
            try await client.insertOrUpdateItems(items, group.cohabitantId, false)

            // Act

            try await client.upsertThanksBatch(["a", "c"], group.own.id, thanks, group.cohabitantId)

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected: [HouseworkItem] = [
                .makeForTest(id: "a", indexedDate: EmulatorFixture.today, thanks: [group.own.id: thanks]),
                .makeForTest(id: "b", indexedDate: EmulatorFixture.today),
                .makeForTest(id: "c", indexedDate: EmulatorFixture.today, thanks: [group.own.id: thanks]),
            ]
            #expect(actual == expected)
        }

        @Test("メモを書くと、ほかのフィールドを変えずにメモだけが変わる")
        func updateMemoChangesOnlyMemo() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let memo = HouseworkMemo(text: "柔軟剤を入れる", checklist: [.init(id: "1", title: "タオル", isChecked: true)])
            try await group.signIn(as: group.own)
            try await client.insertOrUpdateItem(
                .makeForTest(id: "laundry", indexedDate: EmulatorFixture.today, title: "洗濯", point: 10),
                group.cohabitantId
            )

            // Act

            try await client.updateMemo("laundry", memo, group.cohabitantId)

            // Assert

            let actual = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                point: 10,
                memo: memo
            )
            #expect(actual == [expected])
        }

    }

}
