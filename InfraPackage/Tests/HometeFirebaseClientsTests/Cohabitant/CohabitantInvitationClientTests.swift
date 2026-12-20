//
//  CohabitantInvitationClientTests.swift
//  InfraPackage
//

import FirebaseFirestore
import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `CohabitantInvitationClient`（招待の発行・確認・参加）
    @MainActor
    struct CohabitantInvitationClientTests {

        private let client = CohabitantInvitationClient.liveValue
        /// 期限が切れない招待の期限（2100-01-01 00:00:00 UTC）。関数はサーバーの今の時刻で期限を見るため、固定の未来にする
        private let farFuture = Date(timeIntervalSince1970: 4_102_444_800)

        @Test("グループのメンバーが招待を発行すると、そのグループへの24時間有効な招待が保存される")
        func issueStoresInvitation() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let calledAt = Date.now

            // Act

            let actual = try await client.issue()

            // Assert

            let path = invitationPath(actual.token)
            let stored = try #require(try await group.firestoreEmulator.document(at: path))
            guard case let .timestamp(createdAt)? = stored.fields["createdAt"] else {
                Issue.record("招待の作成日時が無い: \(stored)")
                return
            }
            _ = try requireServerTime(createdAt, calledAt: calledAt)
            let expiresAt = createdAt.addingTimeInterval(24 * 60 * 60)
            let expected = EmulatorDocument(path: path, fields: [
                "cohabitantId": .string(group.cohabitantId),
                "createdBy": .string(group.own.id),
                "createdAt": .timestamp(createdAt),
                "expiresAt": .timestamp(expiresAt),
            ])
            #expect(stored == expected)
            let expectedInvitation = CohabitantInvitation(
                token: actual.token,
                cohabitantId: group.cohabitantId,
                expiresAt: expiresAt
            )
            #expect(actual == expectedInvitation)
        }

        @Test("Accountの無いユーザーが招待を発行すると、認証のエラーになる")
        func issueWithoutAccountFails() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let userId = "\(group.cohabitantId)-no-account"
            try await AuthEmulator(environment: .current).createUser(.init(uid: userId, displayName: "未登録"))
            try await group.firebase.signIn(uid: userId)

            // Act & Assert

            await #expect(throws: DomainError.failAuth) {
                try await client.issue()
            }
        }

        @Test("期限内の招待を確かめると、招待した人の名前と期限が返る")
        func fetchReturnsSummary() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let token = "\(group.cohabitantId)-token"
            try await group.firestoreEmulator.write([invitationDocument(token, group: group, expiresAt: farFuture)])
            try await group.signIn(as: group.outsider)

            // Act

            let actual = try await client.fetch(token)

            // Assert

            #expect(actual == CohabitantInvitationSummary(inviterName: "自分", expiresAt: farFuture))
        }

        @Test("期限の切れた招待を確かめると、期限切れのエラーになる")
        func fetchExpiredInvitationFails() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let token = "\(group.cohabitantId)-token"
            try await group.firestoreEmulator.write([
                invitationDocument(token, group: group, expiresAt: EmulatorFixture.now),
            ])
            try await group.signIn(as: group.outsider)

            // Act & Assert

            await #expect(throws: CohabitantInvitationError.expired) {
                try await client.fetch(token)
            }
        }

        @Test("無い招待を確かめると、見つからないエラーになる")
        func fetchMissingInvitationFails() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.outsider)

            // Act & Assert

            await #expect(throws: CohabitantInvitationError.notFound) {
                try await client.fetch("\(group.cohabitantId)-missing")
            }
        }

        @Test("グループに入っていないユーザーが招待で参加すると、グループのメンバーになり、Accountにグループが付く")
        func joinAddsMember() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let token = "\(group.cohabitantId)-token"
            try await group.firestoreEmulator.write([invitationDocument(token, group: group, expiresAt: farFuture)])
            try await group.signIn(as: group.outsider)

            // Act

            let actual = try await client.join(token)

            // Assert

            #expect(actual == CohabitantJoinResult(cohabitantId: group.cohabitantId, isNewMember: true))
            let firestore = Firestore.firestore()
            let cohabitantPath = firestore.cohabitantRef(id: group.cohabitantId).path
            let expectedCohabitant = try EmulatorDocument(
                path: cohabitantPath,
                encoding: CohabitantData(
                    id: group.cohabitantId,
                    members: [group.own.id, group.partner.id, group.outsider.id]
                )
            )
            #expect(try await group.firestoreEmulator.document(at: cohabitantPath) == expectedCohabitant)
            let accountPath = firestore.accountRef(id: group.outsider.id).path
            let expectedAccount = try EmulatorDocument(
                path: accountPath,
                encoding: Account(
                    id: group.outsider.id,
                    userName: group.outsider.userName,
                    cohabitantId: group.cohabitantId
                )
            )
            #expect(try await group.firestoreEmulator.document(at: accountPath) == expectedAccount)
        }

        @Test("すでにそのグループにいるユーザーが招待で参加すると、メンバーを増やさずに、そのグループを返す")
        func joinByMemberIsNotNewMember() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let token = "\(group.cohabitantId)-token"
            try await group.firestoreEmulator.write([invitationDocument(token, group: group, expiresAt: farFuture)])
            try await group.signIn(as: group.partner)

            // Act

            let actual = try await client.join(token)

            // Assert

            #expect(actual == CohabitantJoinResult(cohabitantId: group.cohabitantId, isNewMember: false))
            let cohabitantPath = Firestore.firestore().cohabitantRef(id: group.cohabitantId).path
            let expected = try EmulatorDocument(
                path: cohabitantPath,
                encoding: CohabitantData(id: group.cohabitantId, members: [group.own.id, group.partner.id])
            )
            #expect(try await group.firestoreEmulator.document(at: cohabitantPath) == expected)
        }

    }

}

private extension FirebaseClientsEmulatorTests.CohabitantInvitationClientTests {

    func invitationPath(_ token: String) -> String {
        "Invitation/\(token)"
    }

    /// 自分がグループへ招待した、エミュレーターへ直接書く（ルールを通さない）招待
    func invitationDocument(_ token: String, group: EmulatorTestGroup, expiresAt: Date) -> EmulatorDocument {
        EmulatorDocument(path: invitationPath(token), fields: [
            "cohabitantId": .string(group.cohabitantId),
            "createdBy": .string(group.own.id),
            "createdAt": .timestamp(EmulatorFixture.now),
            "expiresAt": .timestamp(expiresAt),
        ])
    }

}
