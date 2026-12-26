//
//  AnnouncementClientTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `AnnouncementClient`（お知らせの一覧と既読）
    ///
    /// お知らせはグループに紐づかない1つのコレクションで、前に流した分も残る。一覧の確かめに使うお知らせは
    /// 1つのテストでまとめて入れ、返ってきたもののうち自分が入れたものだけを比べる
    @MainActor
    struct AnnouncementClientTests {

        private let client = AnnouncementClient.liveValue

        @Test("一覧には配信中のお知らせだけが新しい順に並び、登録より後のお知らせが未読で、モーダルに出す")
        func listReturnsLiveAnnouncements() async throws {
            // Arrange

            let namespace = UUID().uuidString
            // 未読かどうかは、アカウントの作成日時より後に公開されたかで決まる。作成の前と後に公開日時を取る。
            // 関数はAuthの作成日時を秒までの文字列（metadata.creationTime）で読むので、前のほうは2秒前にする
            let beforeSignUp = Self.millisecondPrecision(.now.addingTimeInterval(-2))
            let group = try await EmulatorTestGroup.seed(namespace: namespace)
            try await Task.sleep(for: .milliseconds(10))
            let afterSignUp = Self.millisecondPrecision(.now)
            let old = announcementDocument("\(namespace)-old", publishedAt: beforeSignUp)
            let new = announcementDocument(
                "\(namespace)-new",
                publishedAt: afterSignUp,
                modalEndAt: afterSignUp.addingTimeInterval(60 * 60)
            )
            let draft = announcementDocument("\(namespace)-draft", publishedAt: nil, status: "draft")
            let expired = announcementDocument(
                "\(namespace)-expired",
                publishedAt: beforeSignUp,
                expireAt: EmulatorFixture.now
            )
            let forNewerApp = announcementDocument(
                "\(namespace)-newer-app",
                publishedAt: afterSignUp,
                minAppVersion: "999.0.0"
            )
            try await group.firestoreEmulator.write([old, new, draft, expired, forNewerApp])
            try await group.signIn(as: group.own)

            // Act

            let actual = try await client.list()

            // Assert

            let expected = AnnouncementList(
                announcements: [
                    announcement("\(namespace)-new", publishedAt: afterSignUp, isUnread: true),
                    announcement("\(namespace)-old", publishedAt: beforeSignUp, isUnread: false),
                ],
                // ほかのテストのお知らせは、このテストのユーザーを作る前に公開されているので未読に数えない
                unreadCount: 1,
                modalAnnouncementId: "\(namespace)-new"
            )
            let own = AnnouncementList(
                announcements: actual.announcements.filter { $0.id.hasPrefix(namespace) },
                unreadCount: actual.unreadCount,
                modalAnnouncementId: actual.modalAnnouncementId
            )
            #expect(own == expected)
        }

        @Test("一覧で表示したお知らせを既読にすると、一覧とモーダルの既読位置がそのお知らせの公開日時になる")
        func markReadStoresReadPosition() async throws {
            // Arrange

            let namespace = UUID().uuidString
            let group = try await EmulatorTestGroup.seed(namespace: namespace)
            let publishedAt = Self.millisecondPrecision(.now.addingTimeInterval(-60))
            // モーダルの期間を持たせず、一覧のテストのモーダルの判定に関わらないようにする
            try await group.firestoreEmulator.write([
                announcementDocument("\(namespace)-read", publishedAt: publishedAt),
            ])
            try await group.signIn(as: group.own)

            // Act

            try await client.markRead("\(namespace)-read", .list)

            // Assert

            let path = "AnnouncementRead/\(group.own.id)"
            let expected = EmulatorDocument(path: path, fields: [
                "listReadAt": .timestamp(publishedAt),
                "modalSeenAt": .timestamp(publishedAt),
            ])
            #expect(try await group.firestoreEmulator.document(at: path) == expected)
        }

        @Test("無いお知らせを既読にすると、見つからないエラーになる")
        func markReadMissingAnnouncementFails() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)

            // Act & Assert

            await #expect(throws: AnnouncementError.notFound) {
                try await client.markRead("\(group.cohabitantId)-missing", .list)
            }
        }

        @Test("サインインしていないときに一覧を読むと、認証のエラーになる")
        func listWithoutSignInFails() async throws {
            // Arrange

            _ = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try? AccountAuthClient.liveValue.signOut()

            // Act & Assert

            await #expect(throws: DomainError.failAuth) {
                try await client.list()
            }
        }

    }

}

private extension FirebaseClientsEmulatorTests.AnnouncementClientTests {

    /// 関数はミリ秒で日時を返すので、入れる日時もミリ秒に切り捨てておく
    static func millisecondPrecision(_ date: Date) -> Date {
        Date(timeIntervalSince1970: (date.timeIntervalSince1970 * 1000).rounded(.down) / 1000)
    }

    /// エミュレーターへ直接書く（ルールを通さない）お知らせ。管理画面が書くものと同じ項目を持たせる
    func announcementDocument(
        _ id: String,
        publishedAt: Date?,
        status: String = "published",
        expireAt: Date? = nil,
        modalEndAt: Date? = nil,
        minAppVersion: String? = nil
    ) -> EmulatorDocument {
        let timestamp: (Date?) -> FirestoreValue = { $0.map(FirestoreValue.timestamp) ?? .null }
        return EmulatorDocument(path: "Announcement/\(id)", fields: [
            "id": .string(id),
            "status": .string(status),
            "title": .string("\(id)のタイトル"),
            "body": .string("\(id)の本文"),
            "linkUrl": .string("https://example.com/\(id)"),
            "minAppVersion": minAppVersion.map(FirestoreValue.string) ?? .null,
            "maxAppVersion": .null,
            "publishedAt": timestamp(publishedAt),
            "expireAt": timestamp(expireAt),
            "modalEndAt": timestamp(modalEndAt),
            "sendsPush": .boolean(false),
            "pushStatus": .string("none"),
            "pushSentAt": .null,
            "pushClaimedAt": .null,
            "createdAt": .timestamp(EmulatorFixture.now),
            "updatedAt": .timestamp(EmulatorFixture.now),
            "createdBy": .string("admin"),
            "updatedBy": .string("admin"),
        ])
    }

    func announcement(_ id: String, publishedAt: Date, isUnread: Bool) -> Announcement {
        Announcement(
            id: id,
            title: "\(id)のタイトル",
            body: "\(id)の本文",
            linkUrl: URL(string: "https://example.com/\(id)"),
            publishedAt: publishedAt,
            updatedAt: EmulatorFixture.now,
            isUnread: isUnread
        )
    }

}
