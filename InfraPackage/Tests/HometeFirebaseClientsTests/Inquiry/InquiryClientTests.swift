//
//  InquiryClientTests.swift
//  InfraPackage
//

import CryptoKit
import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `InquiryClient`（問い合わせの送信・一覧・詳細・追加の送信・既読）
    ///
    /// 問い合わせとメッセージのIDは、関数が送信者のuidとrequestIdから決める（同じ再送で重複させないため）。
    /// 期待値のIDは同じ規則で組み立てる
    @MainActor
    struct InquiryClientTests {

        private let client = InquiryClient.liveValue

        @Test("問い合わせを送ると、受付中の問い合わせと最初のメッセージが作られて返る")
        func createReturnsInquiryAndMessage() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let request = InquiryCreationRequest(requestId: "request-1", category: .bug, body: "アプリが落ちます")
            let calledAt = Date.now

            // Act

            let actual = try await client.create(request)

            // Assert

            let sentAt = try requireServerTime(actual.inquiry.createdAt, calledAt: calledAt)
            let expected = InquiryPostResult(
                inquiry: Inquiry(
                    id: Self.documentId("inquiry", group.own.id, "request-1"),
                    category: .bug,
                    status: .open,
                    createdAt: sentAt,
                    updatedAt: sentAt,
                    lastMessageAt: sentAt,
                    lastMessageSender: .user,
                    hasUnreadReply: false,
                    messageCount: 1
                ),
                message: InquiryMessage(
                    id: Self.documentId("message", "user", group.own.id, "request-1"),
                    sender: .user,
                    body: "アプリが落ちます",
                    createdAt: sentAt
                )
            )
            #expect(actual == expected)
        }

        @Test("同じrequestIdで送り直すと、新しく作らずに最初に作った問い合わせを返す")
        func createWithSameRequestIdReturnsExisting() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let request = InquiryCreationRequest(requestId: "request-1", category: .bug, body: "アプリが落ちます")
            let first = try await client.create(request)

            // Act

            let actual = try await client.create(request)

            // Assert

            #expect(actual == first)
        }

        @Test("一覧には自分の問い合わせだけが更新の新しい順に並び、返信が未読のものの数が付く")
        func listReturnsOwnInquiries() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.firestoreEmulator.write([
                inquiryDocument("older", userId: group.own.id, updatedAt: EmulatorFixture.now, hasUnreadReply: true),
                inquiryDocument("newer", userId: group.own.id, updatedAt: EmulatorFixture.day(1)),
                inquiryDocument("partner", userId: group.partner.id, updatedAt: EmulatorFixture.day(2)),
            ])
            try await group.signIn(as: group.own)

            // Act

            let actual = try await client.list(nil)

            // Assert

            let expected = InquiryListPage(
                inquiries: [
                    inquiry(id: "\(group.own.id)-newer", updatedAt: EmulatorFixture.day(1)),
                    inquiry(id: "\(group.own.id)-older", updatedAt: EmulatorFixture.now, hasUnreadReply: true),
                ],
                nextCursor: nil,
                unreadCount: 1
            )
            #expect(actual == expected)
        }

        @Test("問い合わせを開くと、メッセージが新しい順に返る")
        func fetchReturnsMessages() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let inquiryId = "\(group.own.id)-replied"
            try await group.firestoreEmulator.write(repliedInquiryDocuments(inquiryId, userId: group.own.id))
            try await group.signIn(as: group.own)

            // Act

            let actual = try await client.fetch(inquiryId, nil)

            // Assert

            let expected = InquiryDetailPage(
                inquiry: inquiry(
                    id: inquiryId,
                    updatedAt: Self.repliedAt,
                    hasUnreadReply: true,
                    messageCount: 2,
                    lastMessageSender: .admin
                ),
                messages: [
                    InquiryMessage(id: "reply", sender: .admin, body: "確認します", createdAt: Self.repliedAt),
                    InquiryMessage(id: "first", sender: .user, body: "アプリが落ちます", createdAt: EmulatorFixture.now),
                ],
                nextCursor: nil
            )
            #expect(actual == expected)
        }

        @Test("同居人の問い合わせを開こうとすると、見つからないエラーになる")
        func fetchOthersInquiryFails() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let inquiryId = "\(group.partner.id)-replied"
            try await group.firestoreEmulator.write(repliedInquiryDocuments(inquiryId, userId: group.partner.id))
            try await group.signIn(as: group.own)

            // Act & Assert

            await #expect(throws: InquiryError.notFound) {
                try await client.fetch(inquiryId, nil)
            }
        }

        @Test("メッセージを追加で送ると、問い合わせの件数と最後に送った人・日時が変わる")
        func sendMessageUpdatesInquiry() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let inquiryId = "\(group.own.id)-replied"
            try await group.firestoreEmulator.write(repliedInquiryDocuments(inquiryId, userId: group.own.id))
            try await group.signIn(as: group.own)
            let calledAt = Date.now

            // Act

            let actual = try await client.sendMessage(inquiryId, "request-2", "まだ落ちます")

            // Assert

            let sentAt = try requireServerTime(actual.message.createdAt, calledAt: calledAt)
            let expected = InquiryPostResult(
                inquiry: Inquiry(
                    id: inquiryId,
                    category: .bug,
                    status: .open,
                    createdAt: EmulatorFixture.now,
                    updatedAt: sentAt,
                    lastMessageAt: sentAt,
                    lastMessageSender: .user,
                    hasUnreadReply: true,
                    messageCount: 3
                ),
                message: InquiryMessage(
                    id: Self.documentId("message", "user", group.own.id, "request-2"),
                    sender: .user,
                    body: "まだ落ちます",
                    createdAt: sentAt
                )
            )
            #expect(actual == expected)
        }

        @Test("運営からの返信を既読にすると、返信の未読が消えた問い合わせが返る")
        func markReadClearsUnreadReply() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let inquiryId = "\(group.own.id)-replied"
            try await group.firestoreEmulator.write(repliedInquiryDocuments(inquiryId, userId: group.own.id))
            try await group.signIn(as: group.own)

            // Act

            let actual = try await client.markRead(inquiryId, "reply")

            // Assert

            let expected = inquiry(id: inquiryId, updatedAt: Self.repliedAt, messageCount: 2, lastMessageSender: .admin)
            #expect(actual == expected)
        }

    }

}

private extension FirebaseClientsEmulatorTests.InquiryClientTests {

    /// 運営が返信した日時
    static let repliedAt = EmulatorFixture.now.addingTimeInterval(60 * 60)

    /// 関数がドキュメントIDを決める規則（`deriveInquiryDocumentId`）と同じ、`:`でつないだ値のSHA-256
    static func documentId(_ parts: String...) -> String {
        SHA256.hash(data: Data(parts.joined(separator: ":").utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    /// エミュレーターへ直接書く（ルールを通さない）問い合わせ。IDはユーザーのuidに`suffix`を付けたもの
    func inquiryDocument(
        _ suffix: String,
        userId: String,
        updatedAt: Date,
        hasUnreadReply: Bool = false,
        messageCount: Int = 1,
        lastMessageSender: String = "user",
        lastAdminMessageAt: Date? = nil
    ) -> EmulatorDocument {
        let id = "\(userId)-\(suffix)"
        return EmulatorDocument(path: "Inquiry/\(id)", fields: [
            "id": .string(id),
            "userId": .string(userId),
            "category": .string("bug"),
            "status": .string("open"),
            "client": .map([
                "appVersion": .string("1.0.0 (1)"),
                "osVersion": .string("iOS 27.0.0"),
                "deviceModel": .null,
                "signInProvider": .null,
            ]),
            "createdAt": .timestamp(EmulatorFixture.now),
            "updatedAt": .timestamp(updatedAt),
            "lastMessageAt": .timestamp(updatedAt),
            "lastMessageSender": .string(lastMessageSender),
            "lastAdminMessageAt": lastAdminMessageAt.map(FirestoreValue.timestamp) ?? .null,
            "userLastReadAt": .null,
            "hasUnreadReply": .boolean(hasUnreadReply),
            "messageCount": .integer(Int64(messageCount)),
        ])
    }

    /// 最初のメッセージに運営が返信し、返信がまだ読まれていない問い合わせ
    func repliedInquiryDocuments(_ inquiryId: String, userId: String) -> [EmulatorDocument] {
        let suffix = String(inquiryId.dropFirst(userId.count + 1))
        return [
            inquiryDocument(
                suffix,
                userId: userId,
                updatedAt: Self.repliedAt,
                hasUnreadReply: true,
                messageCount: 2,
                lastMessageSender: "admin",
                lastAdminMessageAt: Self.repliedAt
            ),
            messageDocument(inquiryId, id: "first", sender: "user", body: "アプリが落ちます", createdAt: EmulatorFixture.now),
            messageDocument(inquiryId, id: "reply", sender: "admin", body: "確認します", createdAt: Self.repliedAt),
        ]
    }

    func messageDocument(
        _ inquiryId: String,
        id: String,
        sender: String,
        body: String,
        createdAt: Date
    ) -> EmulatorDocument {
        EmulatorDocument(path: "Inquiry/\(inquiryId)/Messages/\(id)", fields: [
            "id": .string(id),
            "sender": .string(sender),
            "body": .string(body),
            "createdAt": .timestamp(createdAt),
        ])
    }

    /// 一覧・詳細で返る問い合わせ（`inquiryDocument`の既定の内容）
    func inquiry(
        id: String,
        updatedAt: Date,
        hasUnreadReply: Bool = false,
        messageCount: Int = 1,
        lastMessageSender: InquiryMessageSender = .user
    ) -> Inquiry {
        Inquiry(
            id: id,
            category: .bug,
            status: .open,
            createdAt: EmulatorFixture.now,
            updatedAt: updatedAt,
            lastMessageAt: updatedAt,
            lastMessageSender: lastMessageSender,
            hasUnreadReply: hasUnreadReply,
            messageCount: messageCount
        )
    }

}
