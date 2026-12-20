//
//  CohabitantClientTests.swift
//  InfraPackage
//

import FirebaseFirestore
import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `CohabitantClient`
    @MainActor
    struct CohabitantClientTests {

        private let client = CohabitantClient.liveValue

        @Test("購読すると、メンバーが増えたときに新しいメンバーの一覧が届く")
        func addSnapshotListenerDeliversMembersChange() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let listenerId = UUID().uuidString
            try await group.signIn(as: group.own)
            let recorder = await StreamRecorder(client.addSnapshotListener(listenerId, group.cohabitantId)) {
                await client.removeSnapshotListener(listenerId)
            }
            defer { recorder.cancel() }
            await waitUntil { recorder.last != nil }
            let expected = CohabitantData(
                id: group.cohabitantId,
                members: [group.own.id, group.partner.id, group.outsider.id]
            )

            // Act

            // 参加の関数（joincohabitant）がメンバーを足したのに見立てる
            let path = Firestore.firestore().cohabitantRef(id: group.cohabitantId).path
            try await group.firestoreEmulator.write([EmulatorDocument(path: path, encoding: expected)])

            // Assert

            await waitUntil { recorder.last == expected }
            #expect(recorder.last == expected)
        }

        @Test("メンバーではないユーザーが購読すると、拒否されて購読が終わる")
        func outsiderCannotListen() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let listenerId = UUID().uuidString
            try await group.signIn(as: group.outsider)

            // Act

            let recorder = await StreamRecorder(client.addSnapshotListener(listenerId, group.cohabitantId)) {
                await client.removeSnapshotListener(listenerId)
            }
            defer { recorder.cancel() }

            // Assert

            await waitUntil { recorder.failure != nil }
            #expect(firestoreErrorCode(of: recorder.failure) == .permissionDenied)
        }

    }

}
