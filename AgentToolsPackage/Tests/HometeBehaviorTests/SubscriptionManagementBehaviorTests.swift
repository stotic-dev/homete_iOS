//
//  SubscriptionManagementBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// サブスクリプション管理。StoreKitとの境界（`PurchaseClient`）はfixtureで、復元の結果をシナリオで決める
@MainActor
@Suite(.supported(by: .subscriptionManagement))
struct SubscriptionManagementBehaviorTests {

    static let changePlan = ActionDescriptor(
        name: "changePlan",
        summary: "「プランを変更」を押す（プランの一覧を全画面で出す）"
    )
    static let restorePurchases = ActionDescriptor(name: "restorePurchases", summary: "「購入を復元」を押す")
    static let manageSubscription = ActionDescriptor(
        name: "manageSubscription",
        summary: "「解約・管理」を押す（OSのサブスクリプション管理の画面を開く）"
    )
    static let closeAlert = ActionDescriptor(name: "closeAlert", summary: "復元の結果のアラートで「OK」を押す")
    static let closePaywall = ActionDescriptor(name: "closePaywall", summary: "プランの一覧（ペイウォール）を閉じる")
    static let actions = [changePlan, restorePurchases, manageSubscription]

    /// 年額を自動更新で契約中のサブスクリプション管理
    static func screen(
        _ screen: ScreenName = .subscriptionManagement,
        isSubscribed: Bool = true,
        isPresentedPaywall: Bool = false,
        restoreResult: String? = nil,
        openedManageSubscriptionsCount: Int = 0,
        actions: [ActionDescriptor] = actions
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: screen,
            availableActions: actions,
            subscriptionManagement: .init(
                plan: isSubscribed ? "yearly" : "free",
                willRenew: isSubscribed,
                isPlanChange: isSubscribed,
                isPresentedPaywall: isPresentedPaywall,
                restoreResult: restoreResult,
                openedManageSubscriptionsCount: openedManageSubscriptionsCount
            )
        )
    }

    @Test("開くと、契約中のプランと、変更・復元・解約の操作を出す")
    func open() async throws {
        // Act

        let driver = try await BehaviorDriver(.subscriptionManagement)

        // Assert

        #expect(driver.snapshot == Self.screen())
    }

    @Test("「プランを変更」を押すと、プランの一覧をプランの変更として全画面で出す")
    func changePlanTapped() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.subscriptionManagement)

        // Act

        try driver.perform("changePlan")

        // Assert

        #expect(driver.snapshot == Self.screen(
            .subscriptionManagementPaywall,
            isPresentedPaywall: true,
            actions: [Self.closePaywall]
        ))
    }

    @Test("プランの一覧を閉じると、サブスクリプション管理に戻る")
    func closePaywallTapped() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.subscriptionManagement)
        try driver.perform("changePlan")

        // Act

        try driver.perform("closePaywall")

        // Assert

        #expect(driver.snapshot == Self.screen())
    }

    @Test(
        "購入を復元すると、結果のアラートを出し、復元した購入をプランに反映する",
        arguments: [
            (Scenario.subscriptionManagement, "restored", true),
            // 復元できる購入が無ければ、復元した結果（無料プラン）を反映する
            (.subscriptionManagementRestoreNotFound, "notFound", false),
            // 失敗したときは、契約中のプランのまま
            (.subscriptionManagementRestoreFails, "failed", true),
        ]
    )
    func restore(scenario: Scenario, expected: String, isSubscribed: Bool) async throws {
        // Arrange

        let driver = try await BehaviorDriver(scenario)

        // Act

        try await driver.performAndSettle("restorePurchases")

        // Assert

        #expect(driver.snapshot == Self.screen(
            isSubscribed: isSubscribed,
            restoreResult: expected,
            actions: [Self.closeAlert]
        ))
    }

    @Test("復元の結果のアラートを閉じると、サブスクリプション管理に戻る")
    func closeAlertTapped() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.subscriptionManagement)
        try await driver.performAndSettle("restorePurchases")

        // Act

        try driver.perform("closeAlert")

        // Assert

        #expect(driver.snapshot == Self.screen())
    }

    @Test("「解約・管理」を押すと、OSのサブスクリプション管理の画面を開く")
    func manageSubscriptionTapped() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.subscriptionManagement)

        // Act

        try await driver.performAndSettle("manageSubscription")

        // Assert

        #expect(driver.snapshot == Self.screen(openedManageSubscriptionsCount: 1))
    }

}
