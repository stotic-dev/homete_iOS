//
//  PaywallViewModelFixture.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain

let paywallMonthly = PurchasePackage(
    id: "$rc_monthly",
    productIdentifier: "premium_monthly",
    period: .monthly,
    localizedPrice: "¥300",
    localizedPricePerMonth: nil,
    introductoryOffer: nil
)
let paywallYearly = PurchasePackage(
    id: "$rc_annual",
    productIdentifier: "premium_yearly",
    period: .yearly,
    localizedPrice: "¥3,000",
    localizedPricePerMonth: "¥250",
    introductoryOffer: nil
)
/// 年額を契約中
let paywallYearlyInfo = EntitlementInfo(
    isActive: true,
    productIdentifier: "premium_yearly",
    expirationDate: nil,
    willRenew: true
)
/// 契約していない
let paywallFreeInfo = EntitlementInfo(isActive: false, productIdentifier: "", expirationDate: nil, willRenew: false)

/// Paywallのテストで使う、StoreKitとの境界（`PurchaseClient`）を差し替えたViewModel
@MainActor
struct PaywallViewModelFixture {

    /// 記録したエラー
    struct Report: Equatable {

        /// `DomainError`・`PurchaseError`の名前
        let error: String
        let context: [String: String]

    }

    nonisolated static let accountId = "testAccountId"

    let viewModel: PaywallViewModel
    let tasks = TaskTracker()
    let reports = TestBox(value: [Report]())
    let purchasedPackageIds = TestBox(value: [String]())
    let finishCount = TestBox(value: 0)

    init(
        offering: @escaping @Sendable () async throws -> PurchaseOffering = {
            .init(packages: [paywallMonthly, paywallYearly])
        },
        purchase: @escaping @Sendable (String) async throws -> PurchaseResult = { _ in .cancelled },
        restore: @escaping @Sendable () async throws -> EntitlementInfo = { paywallFreeInfo },
        entitlementInfo: EntitlementInfo? = nil
    ) {
        let purchasedPackageIds = purchasedPackageIds
        let purchaseClient = PurchaseClient(
            appUserId: { Self.accountId },
            restorePurchases: restore,
            fetchOffering: offering,
            purchase: { packageId in
                purchasedPackageIds.value.append(packageId)
                return try await purchase(packageId)
            }
        )
        let reports = reports
        let finishCount = finishCount
        viewModel = PaywallViewModel(
            accountId: Self.accountId,
            purchaseClient: purchaseClient,
            errorReportClient: .init { error, context in
                reports.value.append(.init(error: String(describing: error), context: context))
            },
            subscriptionStore: SubscriptionStore(purchaseClient: purchaseClient, entitlementInfo: entitlementInfo),
            tasks: tasks,
            onFinish: { finishCount.value += 1 }
        )
    }

    /// プランの一覧（月額・年額）を取得し終えたViewModel
    static func loaded(
        purchase: @escaping @Sendable (String) async throws -> PurchaseResult = { _ in .cancelled },
        restore: @escaping @Sendable () async throws -> EntitlementInfo = { paywallFreeInfo }
    ) async -> Self {
        let fixture = Self(purchase: purchase, restore: restore)
        await fixture.sendAndWait(.appeared)
        return fixture
    }

    func sendAndWait(_ action: PaywallViewModel.Action) async {
        viewModel.send(action)
        await tasks.waitUntilIdle()
    }

}

/// Paywallのテストで比べる値
extension PaywallViewModelFixture {

    /// プランの一覧を取得し終えたときの表示（年額が先頭）
    static var loadedPhase: PaywallPhase {
        .loaded(.init(packages: [paywallYearly, paywallMonthly]))
    }

    struct PaywallResult: Equatable {

        let state: PaywallViewModel.State
        let reports: [PaywallViewModelFixture.Report]

    }

    struct PurchaseCall: Equatable {

        let state: PaywallViewModel.State
        let packageIds: [String]

    }

    struct CloseResult: Equatable {

        let isClosed: Bool
        let finishCount: Int

    }

}
