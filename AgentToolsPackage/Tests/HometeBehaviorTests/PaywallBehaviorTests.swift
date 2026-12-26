//
//  PaywallBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

private typealias Expected = PaywallExpectations

/// ペイウォール。StoreKitとの境界（`PurchaseClient`）はfixtureで、購入・復元の結果をシナリオで決める
@MainActor
@Suite(.supported(by: .paywall))
struct PaywallBehaviorTests {

    @Test("開くと、プランの一覧を年額を先頭に並べ、年額を選ぶ")
    func open() async throws {
        // Act

        let driver = try await settledPaywallDriver(.paywall)

        // Assert

        #expect(driver.snapshot == Expected.paywallScreen(Expected.loaded(), actions: Expected.loadedActions))
    }

    @Test("月額を押すと、月額を選ぶ")
    func selectPackage() async throws {
        // Arrange

        let driver = try await settledPaywallDriver(.paywall)

        // Act

        try driver.perform("selectPackage", ["id": "$rc_monthly"])

        // Assert

        let expected = Expected.paywallScreen(
            Expected.loaded(selectedPackageId: "$rc_monthly"),
            actions: Expected.loadedActions
        )
        #expect(driver.snapshot == expected)
    }

    @Test("購入を押すと、購入し終えるまでは全画面の通信中の表示で何も操作できない")
    func purchasing() async throws {
        // Arrange

        let driver = try await settledPaywallDriver(.paywall)

        // Act

        try driver.perform("purchase")

        // Assert

        #expect(driver.snapshot == Expected.paywallScreen(Expected.loaded(isProcessing: true), actions: []))
    }

    @Test("購入し終えると、お礼を出して閉じる操作だけを並べ、年額のプレミアムプランになる")
    func purchase() async throws {
        // Arrange

        let driver = try await settledPaywallDriver(.paywall)

        // Act

        try await driver.performAndSettle("purchase")

        // Assert

        let expected = Expected.paywallScreen(
            .init(phase: "completed", selectedPackageId: "$rc_annual"),
            actions: [Expected.close],
            host: .init(isPremium: true, productIdentifier: "premium_yearly")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("お礼から閉じると、ペイウォールを閉じて、開く元の画面に年額のプレミアムプランを出す")
    func closeAfterPurchase() async throws {
        // Arrange

        let driver = try await settledPaywallDriver(.paywall)
        try await driver.performAndSettle("purchase")

        // Act

        try driver.perform("close")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .paywallHost,
            availableActions: [Expected.openPaywall],
            paywallHost: .init(isPremium: true, productIdentifier: "premium_yearly")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("プランの一覧から閉じると、購入せずに開く元の画面へ戻る")
    func close() async throws {
        // Arrange

        let driver = try await settledPaywallDriver(.paywall)

        // Act

        try driver.perform("close")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .paywallHost,
            availableActions: [Expected.openPaywall],
            paywallHost: .init(isPremium: false)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("購入の確認でキャンセルすると、プランの一覧を出したままにする")
    func purchaseCancelled() async throws {
        // Arrange

        let driver = try await settledPaywallDriver(.paywallCancel)

        // Act

        try await driver.performAndSettle("purchase")

        // Assert

        #expect(driver.snapshot == Expected.paywallScreen(Expected.loaded(), actions: Expected.loadedActions))
    }

    @Test("購入が承認待ちになると、承認待ちのアラートを出し、閉じる操作だけを並べる")
    func purchasePending() async throws {
        // Arrange

        let driver = try await settledPaywallDriver(.paywallPending)

        // Act

        try await driver.performAndSettle("purchase")

        // Assert

        let expected = Expected.paywallScreen(
            Expected.loaded(alert: "purchasePending"),
            actions: [Expected.closeAlert]
        )
        #expect(driver.snapshot == expected)
    }

    @Test("購入に失敗すると、失敗のアラートを出し、無料プランのままにする")
    func purchaseFails() async throws {
        // Arrange

        let driver = try await settledPaywallDriver(.paywallFails)

        // Act

        try await driver.performAndSettle("purchase")

        // Assert

        let expected = Expected.paywallScreen(
            Expected.loaded(alert: "purchaseFailed"),
            actions: [Expected.closeAlert]
        )
        #expect(driver.snapshot == expected)
    }

    @Test("アラートの「OK」を押すと、アラートを閉じてプランの一覧の操作に戻る")
    func closeAlert() async throws {
        // Arrange

        let driver = try await settledPaywallDriver(.paywallFails)
        try await driver.performAndSettle("purchase")

        // Act

        try driver.perform("closeAlert")

        // Assert

        #expect(driver.snapshot == Expected.paywallScreen(Expected.loaded(), actions: Expected.loadedActions))
    }

    @Test("復元できる購入が無ければ、見つからなかったアラートを出す")
    func restoreNotFound() async throws {
        // Arrange

        let driver = try await settledPaywallDriver(.paywall)

        // Act

        try await driver.performAndSettle("restore")

        // Assert

        let expected = Expected.paywallScreen(
            Expected.loaded(alert: "restoreNotFound"),
            actions: [Expected.closeAlert]
        )
        #expect(driver.snapshot == expected)
    }

    @Test("年額の購入を復元できると、お礼を出し、年額のプレミアムプランになる")
    func restore() async throws {
        // Arrange

        let driver = try await settledPaywallDriver(.paywallRestorable)

        // Act

        try await driver.performAndSettle("restore")

        // Assert

        let expected = Expected.paywallScreen(
            .init(phase: "completed", selectedPackageId: "$rc_annual"),
            actions: [Expected.close],
            host: .init(isPremium: true, productIdentifier: "premium_yearly")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("復元に失敗すると、失敗のアラートを出す")
    func restoreFails() async throws {
        // Arrange

        let driver = try await settledPaywallDriver(.paywallFails)

        // Act

        try await driver.performAndSettle("restore")

        // Assert

        let expected = Expected.paywallScreen(
            Expected.loaded(alert: "restoreFailed"),
            actions: [Expected.closeAlert]
        )
        #expect(driver.snapshot == expected)
    }

    @Test("プランの一覧を取得できないと、取得の失敗を出し、「もう一度試す」と閉じる操作を並べる")
    func loadFails() async throws {
        // Act

        let driver = try await settledPaywallDriver(.paywallLoadFailsOnce)

        // Assert

        let expected = Expected.paywallScreen(.init(phase: "loadFailed"), actions: [Expected.retry, Expected.close])
        #expect(driver.snapshot == expected)
    }

    @Test("取得の失敗から「もう一度試す」を押すと、取得し直してプランの一覧を出す")
    func retry() async throws {
        // Arrange

        let driver = try await settledPaywallDriver(.paywallLoadFailsOnce)

        // Act

        try await driver.performAndSettle("retry")

        // Assert

        #expect(driver.snapshot == Expected.paywallScreen(Expected.loaded(), actions: Expected.loadedActions))
    }

    @Test("年額を契約中に開くと、年額は契約中として選べず、月額を選ぶ")
    func openForPlanChange() async throws {
        // Act

        let driver = try await settledPaywallDriver(.paywallPlanChange)

        // Assert

        var yearly = Expected.yearly
        yearly.isSubscribed = true
        let expected = Expected.paywallScreen(
            .init(phase: "loaded", packages: [yearly, Expected.monthly], selectedPackageId: "$rc_monthly"),
            actions: Expected.loadedActions,
            host: .init(isPremium: true, productIdentifier: "premium_yearly")
        )
        #expect(driver.snapshot == expected)
    }

}
