//
//  Scenario+SubscriptionManagement.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let subscriptionManagement = Scenario(
        name: "subscription-management",
        summary: "サブスクリプション管理。年額を自動更新で契約中。年額の購入を復元できる",
        root: .subscriptionManagement(.init(restore: .restored, subscribedProductIdentifier: yearlyProductIdentifier))
    )

    static let subscriptionManagementRestoreNotFound = Scenario(
        name: "subscription-management-restore-not-found",
        summary: "subscription-managementと同じ。復元できる購入が無い",
        root: .subscriptionManagement(.init(restore: .notFound, subscribedProductIdentifier: yearlyProductIdentifier))
    )

    static let subscriptionManagementRestoreFails = Scenario(
        name: "subscription-management-restore-fails",
        summary: "subscription-managementと同じ。購入の復元が失敗する",
        root: .subscriptionManagement(.init(restore: .fails, subscribedProductIdentifier: yearlyProductIdentifier))
    )

}

extension Scenario {

    static let yearlyProductIdentifier = FixturePurchaseBackend.yearly.productIdentifier

    @MainActor
    func makeSubscriptionManagementRoot(_ setup: PaywallSetup, tasks: TaskTracker) -> AgentSession.Root {
        let backend = FixturePurchaseBackend(setup: setup, accountId: Self.account.id)
        let host = FixtureSubscriptionManagementHost(
            accountId: Self.account.id,
            subscriptionStore: SubscriptionStore(
                purchaseClient: backend.purchaseClient,
                entitlementInfo: backend.entitlementInfo
            ),
            backend: backend,
            tasks: tasks
        )
        return .subscriptionManagement(host)
    }

}

/// サブスクリプション管理の画面の代役。OSのサブスクリプション管理の画面を開いたことを数える
@MainActor
final class FixtureSubscriptionManagementHost: SubscriptionManagementHosting {

    let subscriptionManagement: SubscriptionManagementViewModel
    var openedManageSubscriptionsCount: Int {
        backend.openedManageSubscriptionsCount
    }

    private let backend: FixturePurchaseBackend

    init(accountId: String, subscriptionStore: SubscriptionStore, backend: FixturePurchaseBackend, tasks: TaskTracker) {
        self.backend = backend
        subscriptionManagement = SubscriptionManagementViewModel(
            accountId: accountId,
            subscriptionStore: subscriptionStore,
            tasks: tasks
        )
    }

}
