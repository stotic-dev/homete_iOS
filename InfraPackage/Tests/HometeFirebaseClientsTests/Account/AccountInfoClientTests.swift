//
//  AccountInfoClientTests.swift
//  InfraPackage
//

import FirebaseFirestore
import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `AccountInfoClient`
    @MainActor
    struct AccountInfoClientTests {

        private let client = AccountInfoClient.liveValue

        @Test("自分のAccountを書き換えると、サーバーに同じ内容で保存される")
        func insertOrUpdateStoresAccount() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let account = Account(id: group.own.id, userName: "新しい名前", cohabitantId: group.cohabitantId)

            // Act

            try await client.insertOrUpdate(account)

            // Assert

            let path = Firestore.firestore().accountRef(id: account.id).path
            let actual = try await group.firestoreEmulator.document(at: path)
            #expect(actual == EmulatorDocument(path: path, fields: [
                "id": .string(group.own.id),
                "userName": .string("新しい名前"),
                "cohabitantId": .string(group.cohabitantId),
                "isPremium": .boolean(false),
            ]))
        }

        @Test("同じグループの同居人のAccountを読める")
        func fetchReturnsPartnerAccount() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)

            // Act

            let actual = try await client.fetch(group.partner.id)

            // Assert

            #expect(actual == Account(id: group.partner.id, userName: "同居人", cohabitantId: group.cohabitantId))
        }

        @Test("FCMトークンを書くと本人だけが読める場所に保存され、旧アプリがAccountに書いたトークンは消える")
        func updateFcmTokenMovesTokenToPrivateDocument() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let firestore = Firestore.firestore()
            let accountPath = firestore.accountRef(id: group.own.id).path
            let tokenPath = firestore.accountFcmTokenRef(accountId: group.own.id).path
            let accountFields: [String: FirestoreValue] = [
                "id": .string(group.own.id),
                "userName": .string("自分"),
                "cohabitantId": .string(group.cohabitantId),
                "isPremium": .boolean(false),
            ]
            try await group.firestoreEmulator.write([
                EmulatorDocument(path: accountPath, fields: accountFields.merging(["fcmToken": .string("old")]) { $1 }),
            ])
            try await group.signIn(as: group.own)

            // Act

            try await client.updateFcmToken(group.own.id, "new-token")

            // Assert

            // サーバーの応答を待たずに返るので、届くまで待つ
            let expected = [
                EmulatorDocument(path: accountPath, fields: accountFields),
                EmulatorDocument(path: tokenPath, fields: ["token": .string("new-token")]),
            ]
            let documents = { [group] in
                try await [
                    group.firestoreEmulator.document(at: accountPath),
                    group.firestoreEmulator.document(at: tokenPath),
                ]
            }
            try await waitUntil { try await documents() == expected }
            #expect(try await documents() == expected)
        }

        @Test("購読すると、サーバー（Functions）がAccountを書き換えたときに新しい内容が届く")
        func addSnapshotListenerDeliversServerChange() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let listenerId = UUID().uuidString
            try await group.signIn(as: group.outsider)
            let recorder = await StreamRecorder(client.addSnapshotListener(listenerId, group.outsider.id)) {
                await client.removeSnapshotListener(listenerId)
            }
            defer { recorder.cancel() }
            await waitUntil { recorder.last != nil }
            let joined = Account(id: group.outsider.id, userName: "よその人", cohabitantId: group.cohabitantId)

            // Act

            // 招待リンクからの参加で、Functionsが`cohabitantId`を書き換えたのに見立てる
            try await group.firestoreEmulator.write([
                EmulatorDocument(path: Firestore.firestore().accountRef(id: joined.id).path, encoding: joined),
            ])

            // Assert

            await waitUntil { recorder.last == joined }
            #expect(recorder.last == joined)
        }

        @Test("自分のAccountのプレミアムプランを書き換えようとすると拒否され、サーバーは変わらない")
        func updatingIsPremiumIsRejected() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.insertOrUpdate(
                    Account(id: group.own.id, userName: "自分", cohabitantId: group.cohabitantId, isPremium: true)
                )
            }

            // Assert

            #expect(firestoreErrorCode(of: error) == .permissionDenied)
            let path = Firestore.firestore().accountRef(id: group.own.id).path
            let expected = try EmulatorDocument(path: path, encoding: group.own)
            #expect(try await group.firestoreEmulator.document(at: path) == expected)
        }

        @Test("グループに入っていないユーザーのAccountは読めない")
        func fetchingOutsiderIsRejected() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.fetch(group.outsider.id)
            }

            // Assert

            #expect(firestoreErrorCode(of: error) == .permissionDenied)
        }

    }

}
