//
//  SettingBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

private typealias Expected = SettingExpectations

/// 設定画面（メニュー）。招待・サインアウト・退会の境界はfixtureで、行ったことを代役が数える
@MainActor
@Suite(.supported(by: .setting))
struct SettingBehaviorTests {

    @Test("開くと、グループに参加しているときのメニューと、問い合わせの未読の数を出す")
    func open() async throws {
        // Act

        let driver = try await settledSettingDriver(.setting)

        // Assert

        #expect(driver.snapshot == Expected.settingScreen())
    }

    @Test("匿名のままなら、Appleアカウントと連携する操作も並べ、押すとApple連携のシートを出す")
    func linkAccount() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingAnonymous)
        let opened = driver.snapshot

        // Act

        try driver.perform("linkAccount")

        // Assert

        #expect(opened == Expected.settingScreen(actions: [
            Expected.tapMenu, Expected.openProfile, Expected.linkAccount, Expected.logout, Expected.deleteAccount,
            Expected.close,
        ]))
        #expect(driver.snapshot == Expected.settingScreen(
            .settingSheet,
            Expected.setting(isPresentedAccountLink: true),
            actions: [Expected.dismissAccountLink]
        ))
    }

    @Test("通知設定を押すとpushで開き、戻ると設定画面に戻る")
    func pushAndBack() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try driver.perform("tapMenu", ["item": "notificationPermission"])
        let pushed = driver.snapshot

        // Act

        try driver.perform("back")

        // Assert

        #expect(pushed == Expected.settingScreen(
            .settingPushed,
            Expected.setting(path: ["notification"]),
            actions: [Expected.back]
        ))
        #expect(driver.snapshot == Expected.settingScreen())
    }

    @Test("ライセンスの一覧で項目を押すと、その詳細を積む")
    func licenseDetail() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try driver.perform("tapMenu", ["item": "license"])
        let list = driver.snapshot

        // Act

        try driver.perform("selectLicense", ["id": "firebase"])

        // Assert

        #expect(list == Expected.settingScreen(
            .settingPushed,
            Expected.setting(path: ["licenseList"]),
            actions: [Expected.back, Expected.selectLicense]
        ))
        #expect(driver.snapshot == Expected.settingScreen(
            .settingPushed,
            Expected.setting(path: ["licenseList", "licenseDetail:firebase"]),
            actions: [Expected.back]
        ))
    }

    @Test("利用規約を押すと、外部のブラウザで開く")
    func openTermsOfService() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)

        // Act

        try driver.perform("tapMenu", ["item": "termsOfService"])

        // Assert

        #expect(driver.snapshot == Expected.settingScreen(Expected.setting(openedExternalPages: ["termsOfService"])))
    }

    @Test("家事テンプレートを押すと全画面で出し、閉じると設定画面に戻る")
    func fullScreen() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try driver.perform("tapMenu", ["item": "taskTemplate"])
        let presented = driver.snapshot

        // Act

        try driver.perform("close")

        // Assert

        #expect(presented == Expected.settingScreen(
            .settingFullScreen,
            Expected.setting(fullScreen: "houseworkTemplate"),
            actions: [Expected.closeFullScreen]
        ))
        #expect(driver.snapshot == Expected.settingScreen())
    }

    @Test("メンバーを招待すると、発行した招待を共有シートで出し、送ると閉じる")
    func shareInvitation() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try await driver.performAndSettle("tapMenu", ["item": "memberInvitation"])
        let sharing = driver.snapshot

        // Act

        try driver.perform("completeShare")

        // Assert

        #expect(sharing == Expected.settingScreen(
            .settingSheet,
            Expected.setting(sharingInvitation: "invitation-token"),
            actions: [Expected.completeShare, Expected.cancelShare]
        ))
        #expect(driver.snapshot == Expected.settingScreen())
    }

    @Test("招待リンクの発行に失敗すると、エラーを出し、閉じると設定画面に戻る")
    func invitationFails() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingInvitationFails)
        try await driver.performAndSettle("tapMenu", ["item": "memberInvitation"])
        let failed = driver.snapshot

        // Act

        try driver.perform("dismissError")

        // Assert

        #expect(failed == Expected.settingScreen(
            Expected.setting(error: "noNetwork"),
            actions: [Expected.dismissError]
        ))
        #expect(driver.snapshot == Expected.settingScreen())
    }

    @Test("ログアウトを確認のアラートで決めると、サインアウトする")
    func logout() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try driver.perform("logout")
        let confirming = driver.snapshot

        // Act

        try await driver.performAndSettle("confirmLogout")

        // Assert

        #expect(confirming == Expected.settingScreen(
            Expected.setting(alert: "logoutConfirm"),
            actions: [Expected.confirmLogout, Expected.cancel]
        ))
        #expect(driver.snapshot == Expected.settingScreen(Expected.setting(signOutCount: 1)))
    }

    @Test("退会を確認のアラートで決めると、退会する")
    func deleteAccount() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)
        try driver.perform("deleteAccount")
        let confirming = driver.snapshot

        // Act

        try await driver.performAndSettle("confirmDeleteAccount")

        // Assert

        #expect(confirming == Expected.settingScreen(
            Expected.setting(alert: "accountDeletionConfirm"),
            actions: [Expected.confirmDeleteAccount, Expected.cancel]
        ))
        #expect(driver.snapshot == Expected.settingScreen(Expected.setting(deletedAccountCount: 1)))
    }

    @Test("自動更新中なら、退会の確認に解約手続きへの導線を出し、押すとサブスクリプションの管理を開く")
    func manageSubscriptionInDeletion() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.settingPremium)
        try driver.perform("deleteAccount")
        let confirming = driver.snapshot

        // Act

        try driver.perform("manageSubscription")

        // Assert

        #expect(confirming == Expected.settingScreen(
            Expected.setting(alert: "accountDeletionConfirm"),
            actions: [Expected.confirmDeleteAccount, Expected.manageSubscription, Expected.cancel]
        ))
        #expect(driver.snapshot == Expected.settingScreen(
            .settingPushed,
            Expected.setting(path: ["subscriptionManagement"]),
            actions: [Expected.back]
        ))
    }

    @Test("閉じるボタンを押すと設定画面を閉じ、何も押せなくなる")
    func close() async throws {
        // Arrange

        let driver = try await settledSettingDriver(.setting)

        // Act

        try driver.perform("close")

        // Assert

        #expect(driver.snapshot == Expected.settingScreen(Expected.setting(isDismissed: true), actions: []))
    }

}
