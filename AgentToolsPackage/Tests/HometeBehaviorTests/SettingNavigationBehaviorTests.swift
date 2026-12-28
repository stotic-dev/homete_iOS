//
//  SettingNavigationBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

private typealias Expected = SettingNavigationExpectations
private typealias Setting = SettingExpectations

/// 設定画面から開いた画面（push・全画面・シート）を、同じセッションのまま重ねて動かす（doc/adr/0086）
@MainActor
@Suite(.supported(by: .setting), .tearsDownScenarios)
struct SettingNavigationBehaviorTests {

    // MARK: - push

    @Test("通知設定を押すと、通知設定の画面を重ね、その画面の状態と操作に戻るボタンを足して出す")
    func pushNotification() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)

        // Act

        try await driver.performAndSettle("tapMenu", ["item": "notificationPermission"])

        // Assert

        #expect(driver.snapshot == Expected.layered(
            SettingNotificationExpectations.notificationScreen(
                .settingNotification,
                .init(isAuthorized: true, reminder: SettingNotificationExpectations.reminder()),
                actions: SettingNotificationExpectations.reminderActions + [Expected.back]
            ),
            (.settingNotification, .push)
        ))
    }

    @Test("通知設定から戻ると、設定画面に戻る")
    func backFromNotification() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": "notificationPermission"])

        // Act

        try await driver.performAndSettle("back")

        // Assert

        #expect(driver.snapshot == Setting.settingScreen())
    }

    @Test("問い合わせの一覧で問い合わせを押すと、設定画面のpathに詳細を積み、詳細を出す")
    func openInquiryDetail() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": "inquiry"])

        // Act

        try await driver.performAndSettle("openInquiry", ["id": "usage"])

        // Assert

        #expect(driver.snapshot == Expected.layered(
            InquiryExpectations.detailScreen(
                .init(
                    inquiryId: "usage",
                    messages: [
                        InquiryExpectations.message("usage-1", "user", "テンプレートの使い方を教えてください"),
                    ]
                ),
                actions: [
                    InquiryExpectations.inputMessage, InquiryExpectations.refreshDetail, InquiryExpectations.back,
                ],
                list: InquiryExpectations.loadedList
            ),
            // 問い合わせの一覧と詳細は、同じ画面（問い合わせ）として1つに重ねる
            (.inquiryDetail, .push)
        ))
    }

    @Test("問い合わせの詳細から戻ると、問い合わせの一覧に戻り、一覧の戻るボタンも出す")
    func backFromInquiryDetail() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": "inquiry"])
        try await driver.performAndSettle("openInquiry", ["id": "usage"])

        // Act

        try await driver.performAndSettle("back")

        // Assert

        #expect(driver.snapshot == Expected.layered(
            InquiryExpectations.listScreen(actions: InquiryExpectations.listActions + [Expected.back]),
            (.inquiryList, .push)
        ))
    }

    @Test("ライセンスの一覧で項目を押すと、詳細を積む")
    func licenseDetail() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": "license"])

        // Act

        try await driver.performAndSettle("selectLicense", ["id": "firebase"])

        // Assert

        #expect(driver.snapshot == Expected.layered(
            AppSnapshot(currentScreen: .licenseDetail, availableActions: [Expected.back]),
            (.licenseList, .push),
            (.licenseDetail, .push)
        ))
    }

    // MARK: - 全画面

    @Test("プレミアムプランを押すと、ペイウォールを全画面で重ねる。閉じるボタンはペイウォールが持つ")
    func presentPaywall() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)

        // Act

        try await driver.performAndSettle("tapMenu", ["item": "premiumPlan"])

        // Assert

        #expect(driver.snapshot == Expected.layered(
            PaywallExpectations.paywallScreen(PaywallExpectations.loaded(), actions: PaywallExpectations.loadedActions),
            (.paywall, .fullScreen)
        ))
    }

    @Test("全画面で出した画面を閉じると、設定画面に戻る", arguments: ["taskTemplate", "frequentHousework", "premiumPlan"])
    func closeFullScreen(item: String) async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": item])

        // Act

        try await driver.performAndSettle("close")

        // Assert

        #expect(driver.snapshot == Setting.settingScreen())
    }

    @Test("テンプレートを作って閉じ、開き直すと、作ったテンプレートを出す（保存先は設定画面と同じ間使い続ける）")
    func reopenHouseworkTemplate() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": "taskTemplate"])
        try await driver.performAndSettle("createTemplate")
        try await driver.performAndSettle("close")

        // Act

        try await driver.performAndSettle("tapMenu", ["item": "taskTemplate"])

        // Assert

        #expect(driver.snapshot == Expected.layered(
            AppSnapshot(
                currentScreen: .houseworkTemplate,
                availableActions: [
                    .init(name: "addHousework", summary: "「家事を追加」を押す（追加のモーダルを出す）"),
                    .init(name: "close", summary: "閉じるボタンを押す（未保存の変更があれば確認を出す）"),
                    .init(name: "removeAds", summary: "広告の「広告を消す」を押す（ペイウォールを出す）"),
                ],
                houseworkTemplate: .init(content: "editing", showsAd: true)
            ),
            (.houseworkTemplate, .fullScreen)
        ))
    }

    @Test("ペイウォールで購入してからテンプレートを開くと、プレミアムプランとして広告を出さない")
    func houseworkTemplateAfterPurchase() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": "premiumPlan"])
        try await driver.performAndSettle("purchase")
        try await driver.performAndSettle("close")

        // Act

        try await driver.performAndSettle("tapMenu", ["item": "taskTemplate"])

        // Assert

        #expect(driver.snapshot == Expected.layered(
            AppSnapshot(
                currentScreen: .houseworkTemplate,
                availableActions: [
                    .init(name: "createTemplate", summary: "「テンプレートを作る」を押す"),
                    .init(name: "close", summary: "閉じるボタンを押す（未保存の変更があれば確認を出す）"),
                ],
                houseworkTemplate: .init(content: "empty")
            ),
            (.houseworkTemplate, .fullScreen)
        ))
    }

    @Test("プレミアムプランなら、いつもの家事を件数の上限なしで出す")
    func frequentHouseworkForPremium() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingPremium)

        // Act

        try await driver.performAndSettle("tapMenu", ["item": "frequentHousework"])

        // Assert

        #expect(driver.snapshot == Expected.layered(
            AppSnapshot(
                currentScreen: .frequentHouseworkManagement,
                availableActions: [
                    .init(name: "add", summary: "「追加」を押す（上限に達していなければ追加のモーダルを出す）"),
                    .init(name: "manageCategories", summary: "「⋯」の「カテゴリを管理」を押す（カテゴリ管理を開く）"),
                    frequentCloseAction,
                ],
                frequentHousework: .init(loadState: "loaded")
            ),
            (.frequentHouseworkManagement, .fullScreen)
        ))
    }

    @Test("サブスクリプション管理で復元の結果のアラートを出している間は、戻るボタンを押せない")
    func noBackWhileRestoreAlert() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingPremium)
        try driver.perform("deleteAccount")
        try await driver.performAndSettle("manageSubscription")

        // Act

        try await driver.performAndSettle("restorePurchases")

        // Assert

        #expect(driver.snapshot == Expected.layered(
            AppSnapshot(
                currentScreen: .subscriptionManagement,
                availableActions: [SubscriptionManagementBehaviorTests.closeAlert],
                subscriptionManagement: .init(
                    plan: "free",
                    willRenew: false,
                    isPlanChange: false,
                    restoreResult: "notFound"
                )
            ),
            (.subscriptionManagement, .push)
        ))
    }

    // MARK: - シート

    @Test("匿名のまま「Appleアカウントと連携」を押すと、Apple連携をシートで重ね、スワイプでも閉じられる")
    func presentAccountLink() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingAnonymous)

        // Act

        try await driver.performAndSettle("linkAccount")

        // Assert

        #expect(driver.snapshot == Expected.layered(
            AppSnapshot(
                currentScreen: .accountLink,
                availableActions: AuthExpectations.accountLinkActions(isClosable: true) + [Expected.swipeToDismiss],
                auth: .init(accountId: "own", isAnonymous: true),
                accountLinkHost: .init(),
                accountLink: .init(entry: "setting", isClosable: true)
            ),
            (.accountLink, .sheet)
        ))
    }

    @Test("Apple連携のシートで連携すると、シートを閉じ、連携済みのメニュー（Apple連携の行が無い）に戻る")
    func linkAccountFromSheet() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingAnonymous)
        try await driver.performAndSettle("linkAccount")

        // Act

        try await driver.performAndSettle("signInWithApple", ["result": "success"])

        // Assert

        #expect(driver.snapshot == Setting.settingScreen())
    }

    @Test("Apple連携のシートをスワイプで閉じると、匿名のままのメニューに戻る")
    func swipeAccountLink() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingAnonymous)
        try await driver.performAndSettle("linkAccount")

        // Act

        try await driver.performAndSettle("dismiss")

        // Assert

        #expect(driver.snapshot == Setting.settingScreen(actions: [
            Setting.tapMenu, Setting.openProfile, Setting.linkAccount, Setting.logout, Setting.deleteAccount,
            Setting.close,
        ]))
    }

    @Test("プロフィールの行を押すと、プロフィール設定をシートで重ねる")
    func presentProfileSetting() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)

        // Act

        try await driver.performAndSettle("openProfile")

        // Assert

        #expect(driver.snapshot == Expected.layered(
            AppSnapshot(
                currentScreen: .profileSetting,
                availableActions: profileSettingActions(),
                profileSetting: .init(
                    userName: "たいち",
                    remainingCharacters: 7,
                    savedUserName: "たいち",
                    accountUserName: "たいち"
                )
            ),
            (.profileSetting, .sheet)
        ))
    }

    @Test("プロフィール設定のシートを閉じると、設定画面に戻る")
    func closeProfileSetting() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("openProfile")

        // Act

        try await driver.performAndSettle("close")

        // Assert

        #expect(driver.snapshot == Setting.settingScreen())
    }

}
