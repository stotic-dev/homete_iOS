//
//  AnnouncementSnapshot.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// お知らせの一覧を開く元の画面（ベル）
public struct AnnouncementListHostSnapshot: Codable, Equatable, Sendable {

    /// ベルのバッジに出す未読の数
    public var unreadCount: Int

    public init(unreadCount: Int) {
        self.unreadCount = unreadCount
    }

    @MainActor
    init(_ host: any AnnouncementListHosting) {
        self.init(unreadCount: host.announcementStore.state.unreadCount)
    }

}

/// お知らせの一覧
public struct AnnouncementListSnapshot: Codable, Equatable, Sendable {

    public struct Row: Codable, Equatable, Sendable {

        public var id: String
        public var title: String
        /// 未読のドットを出しているか
        public var isUnread: Bool

        public init(id: String, title: String, isUnread: Bool) {
            self.id = id
            self.title = title
            self.isUnread = isUnread
        }

    }

    /// 新しい順
    public var announcements: [Row]
    /// 一度でも取得に成功したか（お知らせが1件も無い空と、取得前の空を見分ける）
    public var hasLoaded: Bool
    public var isRefreshing: Bool
    /// 直近の取り直しに失敗していれば、`DomainError`の名前
    public var loadError: String?

    public init(
        announcements: [Row],
        hasLoaded: Bool = true,
        isRefreshing: Bool = false,
        loadError: String? = nil
    ) {
        self.announcements = announcements
        self.hasLoaded = hasLoaded
        self.isRefreshing = isRefreshing
        self.loadError = loadError
    }

    @MainActor
    init(_ viewModel: AnnouncementListViewModel) {
        let state = viewModel.announcementState
        self.init(
            announcements: state.announcements.map {
                .init(id: $0.id, title: $0.title, isUnread: viewModel.state.unreadIds.contains($0.id))
            },
            hasLoaded: state.hasLoaded,
            isRefreshing: state.isRefreshing,
            loadError: state.loadFailure.map(SnapshotName.error)
        )
    }

}

/// お知らせの詳細
public struct AnnouncementDetailSnapshot: Codable, Equatable, Sendable {

    public var id: String
    public var title: String
    public var body: String
    /// 本文の続きなどを案内するページ。無ければ`nil`
    public var linkUrl: String?

    public init(id: String, title: String, body: String, linkUrl: String? = nil) {
        self.id = id
        self.title = title
        self.body = body
        self.linkUrl = linkUrl
    }

    init(_ announcement: Announcement) {
        self.init(
            id: announcement.id,
            title: announcement.title,
            body: announcement.body,
            linkUrl: announcement.linkUrl?.absoluteString
        )
    }

}
