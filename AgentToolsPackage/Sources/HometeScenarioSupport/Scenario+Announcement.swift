//
//  Scenario+Announcement.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let announcements = Scenario(
        name: "announcements",
        summary: "お知らせの一覧を開く元の画面（ベル）。未読のメンテナンスのお知らせと、既読のアップデートのお知らせがある",
        root: .announcementList(AnnouncementSetup())
    )

    static let announcementsEmpty = Scenario(
        name: "announcements-empty",
        summary: "お知らせの一覧を開く元の画面（ベル）。お知らせがまだ1件も無い",
        root: .announcementList(AnnouncementSetup(isEmpty: true))
    )

    static let announcementsOffline = Scenario(
        name: "announcements-offline",
        summary: "announcementsと同じ。起動時の取得を終えた後に、端末がオフラインと分かっている",
        root: .announcementList(AnnouncementSetup()),
        isOffline: true
    )

    static let announcementsLoadFails = Scenario(
        name: "announcements-load-fails",
        summary: "announcementsと同じ。最初の2回の取得（起動時のベルのバッジと、一覧を開いたとき）が失敗する",
        root: .announcementList(AnnouncementSetup(loadFailures: 2))
    )

}

/// お知らせの一覧のシナリオの始め方
public struct AnnouncementSetup: Equatable, Sendable {

    /// お知らせが1件も無いか
    var isEmpty = false
    /// 最初に失敗させる取得の回数
    var loadFailures = 0

}

extension Scenario {

    /// お知らせの一覧を開く元の画面（ベル）を一番下の画面にする
    ///
    /// iOSは起動時にお知らせを取得してベルのバッジに出すので、取得し終えた（または失敗した）状態から始める
    @MainActor
    func makeAnnouncementRoot(_ setup: AnnouncementSetup, tasks: TaskTracker) -> AgentSession.Root {
        let backend = FixtureAnnouncementBackend(
            announcements: setup.isEmpty ? [] : Self.fixtureAnnouncements,
            loadFailures: setup.loadFailures
        )
        let store = AnnouncementStore(announcementClient: backend.client, networkStatusClient: networkStatusClient)
        tasks.run {
            await store.refresh()
        }
        return .announcementList(FixtureAnnouncementListHost(announcementStore: store, tasks: tasks))
    }

}

private extension Scenario {

    /// 新しい順に、未読のメンテナンス `maintenance`（リンクあり）と、既読のアップデート `release`
    static let fixtureAnnouncements: [Announcement] = {
        let yesterday = Scenario.calendar.date(byAdding: .day, value: -1, to: Scenario.now) ?? Scenario.now
        let lastWeek = Scenario.calendar.date(byAdding: .day, value: -7, to: Scenario.now) ?? Scenario.now
        return [
            Announcement(
                id: "maintenance",
                title: "メンテナンスのお知らせ",
                body: "1月5日の2時から4時まで、メンテナンスのため家事の記録を使えません。",
                linkUrl: URL(string: "https://example.com/maintenance"),
                publishedAt: yesterday,
                updatedAt: yesterday,
                isUnread: true
            ),
            Announcement(
                id: "release",
                title: "アップデートのお知らせ",
                body: "家事の記録に画像を添えられるようになりました。",
                linkUrl: nil,
                publishedAt: lastWeek,
                updatedAt: lastWeek,
                isUnread: false
            ),
        ]
    }()

}
