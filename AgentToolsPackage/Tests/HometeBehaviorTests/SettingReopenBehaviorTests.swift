//
//  SettingReopenBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

private typealias Expected = SettingNavigationExpectations
private typealias Setting = SettingExpectations
private typealias Notification = SettingNotificationExpectations
private typealias Inquiry = InquiryExpectations

/// 設定画面から開いた画面で保存し、閉じて開き直しても、iOSと同じく保存した内容が残る
///
/// 開くたびに作り直すのは画面のViewModelだけで、端末・サーバーの保存先とStoreは設定画面と同じ間使い続ける（doc/adr/0086）
@MainActor
@Suite(.supported(by: .setting), .tearsDownScenarios)
struct SettingReopenBehaviorTests {

    @Test("通知設定でふりかえり通知をオフにして戻り、開き直すと、オフのまま出す")
    func notification() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": "notificationPermission"])
        try await driver.performAndSettle("setReminderEnabled", ["isEnabled": "false"])
        try await driver.performAndSettle("back")

        // Act

        try await driver.performAndSettle("tapMenu", ["item": "notificationPermission"])

        // Assert

        #expect(driver.snapshot == Expected.layered(
            Notification.notificationScreen(
                .settingNotification,
                .init(isAuthorized: true, reminder: Notification.reminder(isEnabled: false)),
                actions: [
                    Notification.setReminderEnabled, Notification.setLiveActivityEnabled,
                    Notification.setAnnouncementEnabled, Expected.back,
                ]
            ),
            (.settingNotification, .push)
        ))
    }

    @Test("問い合わせにメッセージを送って戻り、開き直すと、送ったメッセージも出す")
    func inquiry() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": "inquiry"])
        try await driver.performAndSettle("openInquiry", ["id": "usage"])
        try driver.perform("inputBody", ["body": "追加です"])
        try await driver.performAndSettle("submit")
        try await driver.performAndSettle("back")
        try await driver.performAndSettle("back")
        try await driver.performAndSettle("tapMenu", ["item": "inquiry"])

        // Act

        try await driver.performAndSettle("openInquiry", ["id": "usage"])

        // Assert

        #expect(driver.snapshot == Expected.layered(
            Inquiry.detailScreen(
                .init(
                    inquiryId: "usage",
                    messages: [
                        Inquiry.message("usage-1", "user", "テンプレートの使い方を教えてください"),
                        Inquiry.message("sent-1", "user", "追加です"),
                    ]
                ),
                actions: [Inquiry.inputMessage, Inquiry.refreshDetail, Inquiry.back],
                list: .init(inquiries: [Inquiry.usage, Inquiry.bugReport], unreadCount: 1)
            ),
            (.inquiryDetail, .push)
        ))
    }

    @Test("ペイウォールで購入して閉じ、プレミアムプランを開き直すと、購入したプランのサブスクリプション管理を出す")
    func subscription() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": "premiumPlan"])
        try await driver.performAndSettle("purchase")
        try await driver.performAndSettle("close")

        // Act

        try await driver.performAndSettle("tapMenu", ["item": "premiumPlan"])

        // Assert

        #expect(driver.snapshot == Expected.layered(
            AppSnapshot(
                currentScreen: .subscriptionManagement,
                availableActions: SubscriptionManagementBehaviorTests.actions + [Expected.back],
                subscriptionManagement: .init(plan: "yearly", willRenew: true, isPlanChange: true)
            ),
            (.subscriptionManagement, .push)
        ))
    }

    @Test("テンプレートに家事を足して保存し、閉じて開き直して足すと、前に足した家事と違うIDを振る")
    func houseworkTemplate() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": "taskTemplate"])
        try await driver.performAndSettle("createTemplate")
        try await addTemplateHousework(driver, title: "洗濯")
        try await driver.performAndSettle("close")
        try await driver.performAndSettle("tapMenu", ["item": "taskTemplate"])

        // Act

        try await addTemplateHousework(driver, title: "掃除")

        // Assert

        #expect(driver.snapshot == Expected.layered(
            AppSnapshot(
                currentScreen: .houseworkTemplate,
                availableActions: [
                    .init(name: "addHousework", summary: "「家事を追加」を押す（追加のモーダルを出す）"),
                    .init(name: "openHousework", summary: "家事を押す（詳細を開く）", arguments: ["id"]),
                    .init(name: "editHousework", summary: "家事のメニューで「編集」を押す（編集のモーダルを出す）", arguments: ["id"]),
                    .init(
                        name: "deleteFromDay",
                        summary: "曜日の家事のメニューで「削除」を押す（その曜日からだけ外す）",
                        arguments: ["id", "day"]
                    ),
                    .init(
                        name: "moveToDay",
                        summary: "曜日の家事を別の曜日へドラッグする（その曜日にも登録する）",
                        arguments: ["id", "day"]
                    ),
                    .init(name: "close", summary: "閉じるボタンを押す（未保存の変更があれば確認を出す）"),
                    .init(name: "removeAds", summary: "広告の「広告を消す」を押す（ペイウォールを出す）"),
                ],
                houseworkTemplate: .init(
                    content: "editing",
                    // new-1 はテンプレートを作ったときに振る
                    weekly: [.init(day: "friday", items: [
                        .init(id: "new-2", title: "洗濯", point: 30),
                        .init(id: "new-3", title: "掃除", point: 30),
                    ])],
                    version: 2,
                    showsAd: true
                )
            ),
            (.houseworkTemplate, .fullScreen)
        ))
    }

    @Test("いつもの家事を追加して閉じ、開き直すと、追加した家事を出す")
    func frequentHousework() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": "frequentHousework"])
        try driver.perform("add")
        try driver.perform("inputTitle", ["title": "洗濯"])
        try await driver.performAndSettle("confirm")
        try await driver.performAndSettle("close")

        // Act

        try await driver.performAndSettle("tapMenu", ["item": "frequentHousework"])

        // Assert

        #expect(driver.snapshot == Expected.layered(
            AppSnapshot(
                currentScreen: .frequentHouseworkManagement,
                availableActions: frequentManagementActions().filter { $0.name != "import" },
                frequentHousework: .init(
                    loadState: "loaded",
                    sections: [.init(
                        category: .init(id: "uncategorized"),
                        items: [.init(id: "new-1", title: "洗濯", point: 10)]
                    )],
                    limit: .init(count: 1, limit: 10, isReached: false)
                )
            ),
            (.frequentHouseworkManagement, .fullScreen)
        ))
    }

    @Test("プロフィール設定でユーザー名を保存し、開き直すと、保存した名前を出す")
    func profileSetting() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("openProfile")
        try driver.perform("inputUserName", ["name": "はなこ"])
        try await driver.performAndSettle("save")

        // Act

        try await driver.performAndSettle("openProfile")

        // Assert

        #expect(driver.snapshot == Expected.layered(
            AppSnapshot(
                currentScreen: .profileSetting,
                availableActions: profileSettingActions(),
                profileSetting: .init(
                    userName: "はなこ",
                    remainingCharacters: 7,
                    savedUserName: "はなこ",
                    accountUserName: "はなこ"
                )
            ),
            (.profileSetting, .sheet)
        ))
    }

    @Test("デバッグメニューでアプリの評価の記録を書き換えて戻り、開き直すと、書き換えた記録と起こしたことを出す")
    func debugMenu() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": "debugMenu"])
        try await driver.performAndSettle("prepareAppReview", ["trigger": "thanks_count"])
        try await driver.performAndSettle("startLiveActivity")
        try await driver.performAndSettle("back")

        // Act

        try await driver.performAndSettle("tapMenu", ["item": "debugMenu"])

        // Assert

        #expect(driver.snapshot == Expected.layered(
            DebugMenuExpectations.menuScreen(
                .init(
                    appReview: .init(
                        receivedThanksCount: 9,
                        usedDays: 5,
                        requestedTriggers: ["purchase"],
                        hasRequested: false
                    ),
                    effects: .init(startedLiveActivityCount: 1)
                ),
                actions: DebugMenuExpectations.menuActions + [Expected.back]
            ),
            (.debugMenu, .push)
        ))
    }

}

private extension SettingReopenBehaviorTests {

    /// テンプレートの金曜日に家事を足して保存する
    func addTemplateHousework(_ driver: BehaviorDriver, title: String) async throws {
        try driver.perform("addHousework")
        try driver.perform("inputTitle", ["title": title])
        try driver.perform("selectPoint", ["point": "30"])
        try driver.perform("toggleWeekday", ["day": "friday"])
        try driver.perform("confirm")
        try await driver.performAndSettle("save")
    }

}
