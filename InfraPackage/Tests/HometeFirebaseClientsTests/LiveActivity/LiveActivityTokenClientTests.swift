//
//  LiveActivityTokenClientTests.swift
//  InfraPackage
//

import FirebaseFirestore
import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `LiveActivityTokenClient`（`Account/{uid}/Private/liveActivity`）
    ///
    /// ルールで本人にも読み取りを開いていないので、結果はエミュレーターのREST APIで読む。
    /// `updatedAt`はサーバーの時刻（`serverTimestamp`）なので、タイムスタンプであることだけを確かめる
    @MainActor
    struct LiveActivityTokenClientTests {

        private let client = LiveActivityTokenClient.liveValue

        @Test("開始用のトークンを保存すると、トークンと更新日時が書かれる")
        func savePushToStartTokenStoresToken() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)

            // Act

            try await client.savePushToStartToken(group.own.id, "start-token")

            // Assert

            let actual = try await storedFields(group: group)
            #expect(actual == ["pushToStartToken": .string("start-token"), "updatedAt": .timestamp(.distantPast)])
        }

        @Test("更新用のトークンを保存すると、先に保存した開始用のトークンは残る")
        func saveUpdateTokenKeepsPushToStartToken() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            try await client.savePushToStartToken(group.own.id, "start-token")

            // Act

            try await client.saveUpdateToken(group.own.id, "update-token")

            // Assert

            let actual = try await storedFields(group: group)
            let expected: [String: FirestoreValue] = [
                "pushToStartToken": .string("start-token"),
                "updateToken": .string("update-token"),
                "updatedAt": .timestamp(.distantPast),
            ]
            #expect(actual == expected)
        }

        @Test("更新用のトークンを消すと、開始用のトークンだけが残る")
        func deleteUpdateTokenKeepsPushToStartToken() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            try await client.savePushToStartToken(group.own.id, "start-token")
            try await client.saveUpdateToken(group.own.id, "update-token")

            // Act

            try await client.deleteUpdateToken(group.own.id)

            // Assert

            let actual = try await storedFields(group: group)
            #expect(actual == ["pushToStartToken": .string("start-token"), "updatedAt": .timestamp(.distantPast)])
        }

        @Test("トークンを消すと、ドキュメントごと無くなる")
        func deleteRemovesDocument() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            try await client.savePushToStartToken(group.own.id, "start-token")

            // Act

            try await client.delete(group.own.id)

            // Assert

            #expect(try await storedFields(group: group) == nil)
        }

        @Test("空のトークンは拒否され、何も書かれない")
        func emptyTokenIsRejected() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.savePushToStartToken(group.own.id, "")
            }

            // Assert

            #expect(firestoreErrorCode(of: error) == .permissionDenied)
            #expect(try await storedFields(group: group) == nil)
        }

        @Test("同居人のトークンは書けない")
        func partnerTokenIsRejected() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.savePushToStartToken(group.partner.id, "start-token")
            }

            // Assert

            #expect(firestoreErrorCode(of: error) == .permissionDenied)
            #expect(try await storedFields(group: group, accountId: group.partner.id) == nil)
        }

        /// 保存されたフィールド。`updatedAt`がタイムスタンプなら、比べられるよう`.distantPast`に置き換える
        private func storedFields(
            group: EmulatorTestGroup,
            accountId: String? = nil
        ) async throws -> [String: FirestoreValue]? { // swiftlint:disable:this discouraged_optional_collection
            let path = Firestore.firestore().accountLiveActivityTokenRef(accountId: accountId ?? group.own.id).path
            return try await group.firestoreEmulator.document(at: path)?.fields.mapValues { value in
                if case .timestamp = value {
                    return .timestamp(.distantPast)
                }
                return value
            }
        }

    }

}
