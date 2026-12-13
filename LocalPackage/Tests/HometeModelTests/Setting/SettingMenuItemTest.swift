//
//  SettingMenuItemTest.swift
//  SettingFeatureTests
//

// SwiftUIはAppleのプラットフォームにしか無いため、Linuxではこのテストを流さない（doc/adr/0080）
#if canImport(SwiftUI)
import Foundation
@testable import HometeModel
import SwiftUI
import Testing

struct SettingMenuItemTest {

    /// `swift test`のランナーはローカライズを持たず、言語を指定しないと英語の訳になるため、日本語を指定して確かめる
    private let japanese = Locale(identifier: "ja")

    @Test("未購入の場合、プレミアムプラン項目のタイトルは登録訴求文言になる")
    func title_premiumPlanFree_returnsPromotionTitle() {
        // Arrange

        let sut = SettingMenuItem.premiumPlan

        // Act

        let actual = sut.title(plan: .free).resolved(locale: japanese)

        // Assert

        #expect(actual == "プレミアムプランに登録")
    }

    @Test("サブスクリプション購入済みの場合、プレミアムプラン項目のタイトルは登録済み文言になる")
    func title_premiumPlanSubscription_returnsRegisteredTitle() {
        // Arrange

        let sut = SettingMenuItem.premiumPlan
        let plan = SubscriptionPlan.subscription(
            period: .monthly,
            nextRenewalDate: .now,
            willRenew: true
        )

        // Act

        let actual = sut.title(plan: plan).resolved(locale: japanese)

        // Assert

        #expect(actual == "ご登録中のプラン")
    }

    @Test("解約済みのサブスクリプションでも、プレミアムプラン項目のタイトルは登録済み文言になる")
    func title_premiumPlanCanceledSubscription_returnsRegisteredTitle() {
        // Arrange

        let sut = SettingMenuItem.premiumPlan
        let plan = SubscriptionPlan.subscription(
            period: .yearly,
            nextRenewalDate: .now,
            willRenew: false
        )

        // Act

        let actual = sut.title(plan: plan).resolved(locale: japanese)

        // Assert

        #expect(actual == "ご登録中のプラン")
    }

    @Test(
        "プレミアムプラン以外の項目はプラン状態に関わらず固定タイトルを返す",
        arguments: [
            (SettingMenuItem.memberInvitation, "メンバー招待"),
            (SettingMenuItem.taskTemplate, "家事テンプレート"),
            (SettingMenuItem.frequentHousework, "いつもの家事"),
            (SettingMenuItem.inquiry, "お問い合わせ"),
            (SettingMenuItem.termsOfService, "利用規約"),
            (SettingMenuItem.privacyPolicy, "プライバシーポリシー"),
            (SettingMenuItem.license, "ライセンス"),
        ] as [(SettingMenuItem, String)]
    )
    func title_notPremiumPlanItem_returnsFixedTitleRegardlessOfPlan(
        item: SettingMenuItem,
        expectedTitle: String
    ) {
        // Arrange

        let plan = SubscriptionPlan.subscription(
            period: .monthly,
            nextRenewalDate: .now,
            willRenew: true
        )

        // Act

        let actual = item.title(plan: plan).resolved(locale: japanese)

        // Assert

        #expect(actual == expectedTitle)
    }

    @Test("グループ参加済みかつ招待リンクを使える場合、メンバー招待・家事テンプレート・いつもの家事の項目を含む表示項目が返る")
    func displayItems_registeredGroupAndAvailableLink_includesInvitationAndTaskTemplate() {
        // Arrange

        var expected: [SettingMenuItem] = [
            .memberInvitation,
            .taskTemplate,
            .frequentHousework,
            .notificationPermission,
            .premiumPlan,
            .inquiry,
            .termsOfService,
            .privacyPolicy,
            .license,
        ]
        // デバッグメニュー項目はDEBUGビルドにのみ存在する
        #if DEBUG
        expected.append(.debugMenu)
        #endif

        // Act

        let actual = SettingMenuItem.displayItems(
            isRegisteredGroup: true,
            isAvailableInvitationLink: true
        )

        // Assert

        #expect(actual == expected)
    }

    @Test("グループ未参加の場合、メンバー招待・家事テンプレート・いつもの家事の項目を除いた表示項目が返る")
    func displayItems_notRegisteredGroup_excludesInvitationAndTaskTemplate() {
        // Arrange

        var expected: [SettingMenuItem] = [
            .notificationPermission,
            .premiumPlan,
            .inquiry,
            .termsOfService,
            .privacyPolicy,
            .license,
        ]
        // デバッグメニュー項目はDEBUGビルドにのみ存在する
        #if DEBUG
        expected.append(.debugMenu)
        #endif

        // Act

        let actual = SettingMenuItem.displayItems(
            isRegisteredGroup: false,
            isAvailableInvitationLink: true
        )

        // Assert

        #expect(actual == expected)
    }

    @Test("招待リンクを使えないビルドの場合、グループ参加済みでもメンバー招待項目は表示しない")
    func displayItems_unavailableInvitationLink_excludesInvitation() {
        // Arrange

        var expected: [SettingMenuItem] = [
            .taskTemplate,
            .frequentHousework,
            .notificationPermission,
            .premiumPlan,
            .inquiry,
            .termsOfService,
            .privacyPolicy,
            .license,
        ]
        // デバッグメニュー項目はDEBUGビルドにのみ存在する
        #if DEBUG
        expected.append(.debugMenu)
        #endif

        // Act

        let actual = SettingMenuItem.displayItems(
            isRegisteredGroup: true,
            isAvailableInvitationLink: false
        )

        // Assert

        #expect(actual == expected)
    }

}
#endif
