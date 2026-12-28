//
//  SubscriptionManagementViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

@MainActor
struct SubscriptionManagementViewModelTest {

    let tasks = TaskTracker()
    let active = EntitlementInfo(
        isActive: true,
        productIdentifier: "premium_monthly",
        expirationDate: nil,
        willRenew: true
    )
    let inactive = EntitlementInfo(isActive: false, productIdentifier: "", expirationDate: nil, willRenew: false)

    @Test("「プランを変更」を押すと、プランの一覧を全画面で出す")
    func changePlanTapped() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.changePlanTapped)

        // Assert

        #expect(viewModel.state == .init(isPresentedPaywall: true))
    }

    @Test("プランの一覧を閉じると、全画面の表示を消す")
    func paywallDismissed() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.changePlanTapped)

        // Act

        viewModel.send(.paywallDismissed)

        // Assert

        #expect(viewModel.state == .init())
    }

    @Test("契約中なら、プランの一覧をプランの変更として出す")
    func isPlanChange() {
        // Arrange

        let viewModel = makeViewModel(entitlementInfo: active)

        // Act

        let actual = viewModel.isPlanChange

        // Assert

        #expect(actual)
    }

    @Test("「購入を復元」を押すと、復元する間は通信中の表示を出す")
    func restoreProcessing() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.restorePurchasesTapped)

        // Assert

        #expect(viewModel.state == .init(isProcessing: true))
    }

    @Test(
        "購入を復元し終えると、結果のアラートを出す",
        arguments: [
            (true, SubscriptionManagementViewModel.RestoreResult.restored),
            (false, .notFound),
        ]
    )
    func restoreFinished(isActive: Bool, expected: SubscriptionManagementViewModel.RestoreResult) async {
        // Arrange

        let restored = isActive ? active : inactive
        let viewModel = makeViewModel(purchaseClient: .init(appUserId: { "own" }, restorePurchases: { restored }))

        // Act

        viewModel.send(.restorePurchasesTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(restoreResult: expected))
    }

    @Test("購入の復元に失敗すると、失敗のアラートを出す")
    func restoreFailed() async {
        // Arrange

        let viewModel = makeViewModel(purchaseClient: .init(
            appUserId: { "own" },
            restorePurchases: { throw DomainError.noNetwork }
        ))

        // Act

        viewModel.send(.restorePurchasesTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(restoreResult: .failed))
    }

    @Test("復元の結果のアラートを閉じると、アラートを消す")
    func restoreResultDismissed() async {
        // Arrange

        let viewModel = makeViewModel(purchaseClient: .init(appUserId: { "own" }))
        viewModel.send(.restorePurchasesTapped)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.restoreResultDismissed)

        // Assert

        #expect(viewModel.state == .init())
    }

    @Test("「解約・管理」を押すと、OSのサブスクリプション管理の画面を開き、開き終えたら通信中の表示を消す")
    func manageSubscriptionTapped() async {
        // Arrange

        let openedCount = TestBox(value: 0)
        let viewModel = makeViewModel(purchaseClient: .init(showManageSubscriptions: { openedCount.value += 1 }))

        // Act

        viewModel.send(.manageSubscriptionTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init())
        #expect(openedCount.value == 1)
    }

}

private extension SubscriptionManagementViewModelTest {

    func makeViewModel(
        purchaseClient: PurchaseClient = .init(),
        entitlementInfo: EntitlementInfo? = nil
    ) -> SubscriptionManagementViewModel {
        SubscriptionManagementViewModel(
            accountId: "own",
            subscriptionStore: SubscriptionStore(purchaseClient: purchaseClient, entitlementInfo: entitlementInfo),
            tasks: tasks
        )
    }

}
