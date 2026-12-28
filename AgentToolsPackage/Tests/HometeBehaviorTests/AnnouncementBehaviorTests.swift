//
//  AnnouncementBehaviorTests.swift
//  AgentToolsPackage
//

import Foundation
import HometeIntrospection
import HometeScenarioSupport
import Testing

/// お知らせの一覧と詳細。開く元の画面（ベル）は代役（`FixtureAnnouncementListHost`）が受け持つ。
/// お知らせのClientはfixtureにしか向けていないので、fixtureでしか動かせない（`Scenario.requiresFixture`）
@MainActor
@Suite(.supported(by: .announcements))
struct AnnouncementBehaviorTests {

    @Test("始めると、起動時に取得した未読の数をベルのバッジに出す")
    func start() async throws {
        // Act

        let driver = try await settledAnnouncementDriver(.announcements)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .announcementListHost,
            availableActions: [openAnnouncementsAction],
            announcementListHost: .init(unreadCount: 1)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("ベルを押すと一覧を出し、未読のお知らせにドットを出したまま、バッジを消す")
    func openList() async throws {
        // Arrange

        let driver = try await settledAnnouncementDriver(.announcements)

        // Act

        try await driver.performAndSettle("openAnnouncements")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .announcementList,
            availableActions: listActions(hasAnnouncements: true),
            announcementListHost: .init(unreadCount: 0),
            announcementList: .init(announcements: [maintenanceRow(isUnread: true), releaseRow])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("オフラインと分かっていれば、ベルを押して一覧を出しても既読にせず、バッジを残す")
    func openListOffline() async throws {
        // Arrange

        let driver = try await settledAnnouncementDriver(.announcementsOffline)

        // Act

        try await driver.performAndSettle("openAnnouncements")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .announcementList,
            availableActions: listActions(hasAnnouncements: true),
            announcementListHost: .init(unreadCount: 1),
            announcementList: .init(announcements: [maintenanceRow(isUnread: true), releaseRow])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("お知らせを押すと詳細を開き、一覧のドットを消す")
    func openAnnouncement() async throws {
        // Arrange

        let driver = try await settledAnnouncementDriver(.announcements)
        try await driver.performAndSettle("openAnnouncements")

        // Act

        try await driver.performAndSettle("openAnnouncement", ["id": "maintenance"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .announcementDetail,
            availableActions: [ActionDescriptor(name: "back", summary: "お知らせの詳細から一覧へ戻る")],
            announcementListHost: .init(unreadCount: 0),
            announcementList: .init(announcements: [maintenanceRow(isUnread: false), releaseRow]),
            announcementDetail: .init(
                id: "maintenance",
                title: "メンテナンスのお知らせ",
                body: "1月5日の2時から4時まで、メンテナンスのため家事の記録を使えません。",
                linkUrl: "https://example.com/maintenance"
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("詳細から戻ると、ドットを消した一覧に戻る")
    func backFromDetail() async throws {
        // Arrange

        let driver = try await settledAnnouncementDriver(.announcements)
        try await driver.performAndSettle("openAnnouncements")
        try await driver.performAndSettle("openAnnouncement", ["id": "maintenance"])

        // Act

        try await driver.performAndSettle("back")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .announcementList,
            availableActions: listActions(hasAnnouncements: true),
            announcementListHost: .init(unreadCount: 0),
            announcementList: .init(announcements: [maintenanceRow(isUnread: false), releaseRow])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("詳細から戻ったあとも、別のお知らせを押すとその詳細を開ける")
    func openAnotherAnnouncementAfterBack() async throws {
        // Arrange

        let driver = try await settledAnnouncementDriver(.announcements)
        try await driver.performAndSettle("openAnnouncements")
        try await driver.performAndSettle("openAnnouncement", ["id": "maintenance"])
        try await driver.performAndSettle("back")

        // Act

        try await driver.performAndSettle("openAnnouncement", ["id": "release"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .announcementDetail,
            availableActions: [ActionDescriptor(name: "back", summary: "お知らせの詳細から一覧へ戻る")],
            announcementListHost: .init(unreadCount: 0),
            announcementList: .init(announcements: [maintenanceRow(isUnread: false), releaseRow]),
            announcementDetail: .init(
                id: "release",
                title: "アップデートのお知らせ",
                body: "家事の記録に画像を添えられるようになりました。"
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("閉じるボタンを押すと一覧を閉じ、バッジは消えたまま")
    func close() async throws {
        // Arrange

        let driver = try await settledAnnouncementDriver(.announcements)
        try await driver.performAndSettle("openAnnouncements")

        // Act

        try await driver.performAndSettle("close")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .announcementListHost,
            availableActions: [openAnnouncementsAction],
            announcementListHost: .init(unreadCount: 0)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("一覧を閉じて開き直すと、サーバーで既読になっているのでドットを出さない")
    func reopenAfterRead() async throws {
        // Arrange

        let driver = try await settledAnnouncementDriver(.announcements)
        try await driver.performAndSettle("openAnnouncements")
        try await driver.performAndSettle("dismiss")

        // Act

        try await driver.performAndSettle("openAnnouncements")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .announcementList,
            availableActions: listActions(hasAnnouncements: true),
            announcementListHost: .init(unreadCount: 0),
            announcementList: .init(announcements: [maintenanceRow(isUnread: false), releaseRow])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("お知らせが1件も無ければ、空の一覧で取り直しと閉じる操作だけを並べる")
    func openEmptyList() async throws {
        // Arrange

        let driver = try await settledAnnouncementDriver(.announcementsEmpty)

        // Act

        try await driver.performAndSettle("openAnnouncements")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .announcementList,
            availableActions: listActions(hasAnnouncements: false),
            announcementListHost: .init(unreadCount: 0),
            announcementList: .init(announcements: [])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("起動時と開いたときの取得に失敗すると、「再読み込み」だけを並べる")
    func openListFails() async throws {
        // Arrange

        let driver = try await settledAnnouncementDriver(.announcementsLoadFails)

        // Act

        try await driver.performAndSettle("openAnnouncements")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .announcementList,
            availableActions: [
                ActionDescriptor(name: "retry", summary: "取得に失敗したときの「再読み込み」を押す"),
            ] + closeActions,
            announcementListHost: .init(unreadCount: 0),
            announcementList: .init(announcements: [], hasLoaded: false, loadError: "noNetwork")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("「再読み込み」を押すと取り直し、未読のお知らせにドットを出す")
    func retry() async throws {
        // Arrange

        let driver = try await settledAnnouncementDriver(.announcementsLoadFails)
        try await driver.performAndSettle("openAnnouncements")

        // Act

        try await driver.performAndSettle("retry")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .announcementList,
            availableActions: listActions(hasAnnouncements: true),
            announcementListHost: .init(unreadCount: 0),
            announcementList: .init(announcements: [maintenanceRow(isUnread: true), releaseRow])
        )
        #expect(driver.snapshot == expected)
    }

}

private extension AnnouncementBehaviorTests {

    /// iOSが起動時にお知らせを取得してベルのバッジに出すのと同じく、起動時の取得を終えてから始める
    func settledAnnouncementDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
        let driver = try await BehaviorDriver(scenario)
        await driver.introspector.settle()
        return driver
    }

    var openAnnouncementsAction: ActionDescriptor {
        ActionDescriptor(name: "openAnnouncements", summary: "ベルを押す（お知らせの一覧を出す）")
    }

    var closeActions: [ActionDescriptor] {
        [
            ActionDescriptor(name: "close", summary: "閉じるボタンを押す（一覧を閉じる）"),
            ActionDescriptor(name: "dismiss", summary: "一覧のシートを下へスワイプして閉じる"),
        ]
    }

    var releaseRow: AnnouncementListSnapshot.Row {
        .init(id: "release", title: "アップデートのお知らせ", isUnread: false)
    }

    func maintenanceRow(isUnread: Bool) -> AnnouncementListSnapshot.Row {
        .init(id: "maintenance", title: "メンテナンスのお知らせ", isUnread: isUnread)
    }

    func listActions(hasAnnouncements: Bool) -> [ActionDescriptor] {
        let refresh = ActionDescriptor(name: "refresh", summary: "一覧を下へ引っ張って取り直す")
        guard hasAnnouncements else { return [refresh] + closeActions }
        return [
            ActionDescriptor(name: "openAnnouncement", summary: "お知らせを押す（詳細を開く）", arguments: ["id"]),
            refresh,
        ] + closeActions
    }

}
