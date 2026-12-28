//
//  AppIntrospector+Announcement.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

// MARK: - お知らせの一覧

extension AppIntrospector {

    static let announcementActionNames: Set<String> = [
        "openAnnouncements", "openAnnouncement", "refresh", "retry", "close", "dismiss", "back",
    ]

    func announcementScreen(_ host: any AnnouncementListHosting) -> ScreenName {
        guard let list = host.list else { return .announcementListHost }
        return list.state.detail == nil ? .announcementList : .announcementDetail
    }

    func announcementSnapshot(_ host: any AnnouncementListHosting, actions: [ActionDescriptor]) -> AppSnapshot {
        AppSnapshot(
            currentScreen: announcementScreen(host),
            availableActions: actions,
            announcementListHost: AnnouncementListHostSnapshot(host),
            announcementList: host.list.map(AnnouncementListSnapshot.init),
            announcementDetail: host.list?.state.detail.map(AnnouncementDetailSnapshot.init)
        )
    }

    func announcementActions(_ host: any AnnouncementListHosting) -> [AvailableAction] {
        guard let list = host.list else {
            return [
                AvailableAction("openAnnouncements", summary: "ベルを押す（お知らせの一覧を出す）") { _ in
                    host.openList()
                },
            ]
        }
        // 詳細を開いている間は、一覧の閉じるボタンは見えない。リンクを開く操作はブラウザに任せるので並べない
        if list.state.detail != nil {
            return [
                AvailableAction("back", summary: "お知らせの詳細から一覧へ戻る") { _ in
                    list.send(.detailDismissed)
                },
            ]
        }
        return announcementListContentActions(list) + [
            AvailableAction("close", summary: "閉じるボタンを押す（一覧を閉じる）") { _ in
                list.send(.closeTapped)
            },
            AvailableAction("dismiss", summary: "一覧のシートを下へスワイプして閉じる") { _ in
                host.dismissList()
            },
        ]
    }

}

private extension AppIntrospector {

    /// iOSの`AnnouncementListView`と同じく、お知らせがあれば一覧、取得済みで空なら空の案内、
    /// 取得に失敗していれば「再読み込み」、それ以外（取得中）は何も出さない
    func announcementListContentActions(_ list: AnnouncementListViewModel) -> [AvailableAction] {
        let state = list.announcementState
        let refresh = AvailableAction("refresh", summary: "一覧を下へ引っ張って取り直す") { _ in
            list.send(.refreshPulled)
        }
        if !state.announcements.isEmpty {
            let ids = Set(state.announcements.map(\.id))
            return [
                AvailableAction(
                    "openAnnouncement",
                    summary: "お知らせを押す（詳細を開く）",
                    arguments: ["id"]
                ) { arguments throws(IntrospectionError) in
                    try list.send(.announcementTapped(id: Self.checklistItemId(arguments, in: ids)))
                },
                refresh,
            ]
        }
        if state.hasLoaded {
            return [refresh]
        }
        if !state.isRefreshing, state.loadFailure != nil {
            return [
                AvailableAction("retry", summary: "取得に失敗したときの「再読み込み」を押す") { _ in
                    list.send(.retryTapped)
                },
            ]
        }
        return []
    }

}

@MainActor
public extension AgentSession.Root {

    /// お知らせの一覧を開く元の画面（ダッシュボードのベル）
    static func announcementList(_ host: any AnnouncementListHosting) -> Self {
        Self(
            screen: { $0.announcementScreen(host) },
            snapshot: { $0.announcementSnapshot(host, actions: $1) },
            actions: { $0.announcementActions(host) }
        )
    }

}
