//
//  PaywallExpectations.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport

/// ペイウォールのシナリオを開き、プランの取得を待ったドライバー
@MainActor
func settledPaywallDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
    let driver = try await BehaviorDriver(scenario)
    await driver.introspector.settle()
    return driver
}

/// ペイウォールの行動テストで使う、期待する値
enum PaywallExpectations {

    static let yearly = PaywallSnapshot.Package(
        id: "$rc_annual",
        productIdentifier: "premium_yearly",
        period: "yearly",
        price: "¥3,000",
        pricePerMonth: "¥250"
    )
    static let monthly = PaywallSnapshot.Package(
        id: "$rc_monthly",
        productIdentifier: "premium_monthly",
        period: "monthly",
        price: "¥300"
    )

    static let selectPackage = ActionDescriptor(
        name: "selectPackage",
        summary: "プランを押して選ぶ（id: プランのID。契約中のプランは選べない）",
        arguments: ["id"]
    )
    static let purchase = ActionDescriptor(name: "purchase", summary: "購入のボタンを押す（選んでいるプランを購入する）")
    static let restore = ActionDescriptor(name: "restore", summary: "「購入を復元」を押す")
    static let close = ActionDescriptor(name: "close", summary: "閉じるボタンを押す")
    static let closeAlert = ActionDescriptor(name: "closeAlert", summary: "アラートの「OK」を押す")
    static let retry = ActionDescriptor(name: "retry", summary: "「もう一度試す」を押す（プランの一覧を取得し直す）")
    static let openPaywall = ActionDescriptor(
        name: "openPaywall",
        summary: "プレミアムプランの案内を押す（ペイウォールを全画面で出す）"
    )

    /// プランの一覧を出しているときの操作
    static let loadedActions = [selectPackage, purchase, restore, close]

    /// 年額を先頭に、年額を選んで並べたペイウォール
    static func loaded(
        selectedPackageId: String = "$rc_annual",
        alert: String? = nil,
        isProcessing: Bool = false
    ) -> PaywallSnapshot {
        PaywallSnapshot(
            phase: "loaded",
            packages: [yearly, monthly],
            selectedPackageId: selectedPackageId,
            alert: alert,
            isProcessing: isProcessing
        )
    }

    /// ペイウォールを出している画面
    static func paywallScreen(
        _ paywall: PaywallSnapshot,
        actions: [ActionDescriptor],
        host: PaywallHostSnapshot = .init(isPremium: false)
    ) -> AppSnapshot {
        AppSnapshot(currentScreen: .paywall, availableActions: actions, paywallHost: host, paywall: paywall)
    }

}
