//
//  Scenario+Paywall.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let paywall = Scenario(
        name: "paywall",
        summary: "ペイウォールを開いた状態（無料プラン）。月額・年額を並べる。購入はできるが、復元できる購入は無い",
        root: .paywall(.init())
    )

    static let paywallCancel = Scenario(
        name: "paywall-cancel",
        summary: "paywallと同じ。購入の確認でキャンセルする",
        root: .paywall(.init(purchase: .cancelled))
    )

    static let paywallPending = Scenario(
        name: "paywall-pending",
        summary: "paywallと同じ。購入が承認待ちになる",
        root: .paywall(.init(purchase: .pending))
    )

    static let paywallFails = Scenario(
        name: "paywall-fails",
        summary: "paywallと同じ。購入も復元も失敗する",
        root: .paywall(.init(purchase: .fails, restore: .fails))
    )

    static let paywallRestorable = Scenario(
        name: "paywall-restorable",
        summary: "paywallと同じ。年額の購入を復元できる",
        root: .paywall(.init(restore: .restored))
    )

    static let paywallLoadFailsOnce = Scenario(
        name: "paywall-load-fails-once",
        summary: "paywallと同じ。最初のプランの取得だけ失敗する",
        root: .paywall(.init(loadFailures: 1))
    )

    static let paywallPlanChange = Scenario(
        name: "paywall-plan-change",
        summary: "paywallと同じ。年額を契約中で、プランを変えるために開く（年額は選べない）",
        root: .paywall(.init(subscribedProductIdentifier: FixturePurchaseBackend.yearly.productIdentifier))
    )

}

extension Scenario {

    @MainActor
    func makePaywallRoot(_ setup: PaywallSetup, tasks: TaskTracker) -> AgentSession.Root {
        let backend = FixturePurchaseBackend(setup: setup, accountId: Self.account.id)
        let host = FixturePaywallHost(
            accountId: Self.account.id,
            purchaseClient: backend.purchaseClient,
            entitlementInfo: backend.entitlementInfo,
            tasks: tasks
        )
        host.openPaywall()
        return .paywall(host)
    }

}
