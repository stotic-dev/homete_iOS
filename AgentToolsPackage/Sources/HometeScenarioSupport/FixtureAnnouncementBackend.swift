//
//  FixtureAnnouncementBackend.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

/// お知らせを配信するサーバーの代わり
///
/// 決まったお知らせを返し、既読にした位置を覚えて、次の取得から未読の数を減らす。最初の`loadFailures`回の取得は失敗する
public actor FixtureAnnouncementBackend {

    /// 既読にしたお知らせのIDと、どこで表示したか（`list`・`modal`）
    public private(set) var readRequests: [ReadRequest] = []
    private let announcements: [Announcement]
    private var remainingLoadFailures: Int
    /// 一覧で既読にした位置
    private var listReadUntil: Date?

    public struct ReadRequest: Equatable, Sendable {

        public let announcementId: String
        public let scope: String

        public init(announcementId: String, scope: String) {
            self.announcementId = announcementId
            self.scope = scope
        }

    }

    /// - Parameters:
    ///   - announcements: `publishedAt`の新しい順
    ///   - loadFailures: 最初に失敗させる取得の回数
    init(announcements: [Announcement], loadFailures: Int) {
        self.announcements = announcements
        remainingLoadFailures = loadFailures
    }

    nonisolated var client: AnnouncementClient {
        .init(
            list: { try await self.list() },
            markRead: { id, scope in await self.markRead(id, scope: scope) }
        )
    }

}

private extension FixtureAnnouncementBackend {

    func list() throws -> AnnouncementList {
        if remainingLoadFailures > 0 {
            remainingLoadFailures -= 1
            throw DomainError.noNetwork
        }
        let listed = announcements.map { announcement in
            let isRead = listReadUntil.map { announcement.publishedAt <= $0 } ?? false
            return Announcement(
                id: announcement.id,
                title: announcement.title,
                body: announcement.body,
                linkUrl: announcement.linkUrl,
                publishedAt: announcement.publishedAt,
                updatedAt: announcement.updatedAt,
                isUnread: announcement.isUnread && !isRead
            )
        }
        return .init(announcements: listed, unreadCount: listed.count(where: \.isUnread), modalAnnouncementId: nil)
    }

    func markRead(_ id: String, scope: AnnouncementReadScope) {
        readRequests.append(.init(announcementId: id, scope: scope.rawValue))
        guard scope == .list, let announcement = announcements.first(where: { $0.id == id }) else { return }
        listReadUntil = max(listReadUntil ?? announcement.publishedAt, announcement.publishedAt)
    }

}
