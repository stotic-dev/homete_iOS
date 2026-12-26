//
//  FixturePaywallHost.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

/// ペイウォールを開く元の画面の代役
///
/// iOSでは`PaywallGate`がApple連携と、購入者（RevenueCatのApp User ID）をアカウントに結び付ける準備を済ませてから出す。
/// 代役は準備が済んだ状態から始め、ペイウォールを開くことと、閉じた後に今のプランを出すことだけをする。
@MainActor
public final class FixturePaywallHost: PaywallHosting {

    public let subscriptionStore: SubscriptionStore
    public private(set) var paywall: PaywallViewModel?

    private let accountId: String
    private let purchaseClient: PurchaseClient
    private let tasks: TaskTracker

    init(accountId: String, purchaseClient: PurchaseClient, entitlementInfo: EntitlementInfo?, tasks: TaskTracker) {
        self.accountId = accountId
        self.purchaseClient = purchaseClient
        self.tasks = tasks
        subscriptionStore = SubscriptionStore(purchaseClient: purchaseClient, entitlementInfo: entitlementInfo)
    }

    public func openPaywall() {
        let paywall = PaywallViewModel(
            accountId: accountId,
            purchaseClient: purchaseClient,
            errorReportClient: .previewValue,
            subscriptionStore: subscriptionStore,
            tasks: tasks,
            onFinish: { [weak self] in
                self?.paywall = nil
            }
        )
        self.paywall = paywall
        // iOSでは出した直後の`.task`で送る
        paywall.send(.appeared)
    }

}

/// ペイウォールのシナリオで、StoreKitとの境界（`PurchaseClient`）の代わりに返す結果
public struct PaywallSetup: Sendable {

    public enum PurchaseOutcome: Sendable {

        case purchased
        case cancelled
        /// 承認待ち（ペアレンタルコントロールの「承認と購入のリクエスト」など）
        case pending
        case fails

    }

    public enum RestoreOutcome: Sendable {

        /// 年額の購入を復元できる
        case restored
        /// 復元できる購入が無い
        case notFound
        case fails

    }

    let purchase: PurchaseOutcome
    let restore: RestoreOutcome
    /// 最初の何回のプランの取得を失敗させるか
    let loadFailures: Int
    /// 開いた時点で契約しているプランのプロダクトID。無料プランなら`nil`
    let subscribedProductIdentifier: String?

    public init(
        purchase: PurchaseOutcome = .purchased,
        restore: RestoreOutcome = .notFound,
        loadFailures: Int = 0,
        subscribedProductIdentifier: String? = nil
    ) {
        self.purchase = purchase
        self.restore = restore
        self.loadFailures = loadFailures
        self.subscribedProductIdentifier = subscribedProductIdentifier
    }

}

/// ペイウォールのシナリオの、StoreKitとの境界の代わり
///
/// 並べるプランは月額（`$rc_monthly`）・年額（`$rc_annual`）の順で返す（年額を先頭に並べ替えるのはViewModel）。
/// 購入者のIDは、はじめからアカウントのIDにしておく（`PaywallGate`の準備が済んだ状態）。
final class FixturePurchaseBackend: @unchecked Sendable {

    static let monthly = PurchasePackage(
        id: "$rc_monthly",
        productIdentifier: "premium_monthly",
        period: .monthly,
        localizedPrice: "¥300",
        localizedPricePerMonth: nil,
        introductoryOffer: nil
    )
    static let yearly = PurchasePackage(
        id: "$rc_annual",
        productIdentifier: "premium_yearly",
        period: .yearly,
        localizedPrice: "¥3,000",
        localizedPricePerMonth: "¥250",
        introductoryOffer: nil
    )

    private let setup: PaywallSetup
    private let accountId: String
    /// 呼ばれるのはMainActorのViewModelからだけなので、排他はしない
    private var remainingLoadFailures: Int
    /// OSのサブスクリプション管理の画面を開いた回数。上と同じく排他はしない
    private(set) var openedManageSubscriptionsCount = 0

    init(setup: PaywallSetup, accountId: String) {
        self.setup = setup
        self.accountId = accountId
        remainingLoadFailures = setup.loadFailures
    }

    var purchaseClient: PurchaseClient {
        PurchaseClient(
            appUserId: { [accountId] in accountId },
            showManageSubscriptions: { [self] in
                openedManageSubscriptionsCount += 1
            },
            restorePurchases: { [setup] in
                switch setup.restore {
                case .restored:
                    return Self.activeInfo(productIdentifier: Self.yearly.productIdentifier)

                case .notFound:
                    return Self.freeInfo

                case .fails:
                    throw DomainError.noNetwork
                }
            },
            fetchOffering: { [self] in
                if remainingLoadFailures > 0 {
                    remainingLoadFailures -= 1
                    throw DomainError.noNetwork
                }
                return PurchaseOffering(packages: [Self.monthly, Self.yearly])
            },
            purchase: { [setup] packageId in
                switch setup.purchase {
                case .purchased:
                    let package = [Self.monthly, Self.yearly].first { $0.id == packageId }
                    return .purchased(Self.activeInfo(productIdentifier: package?.productIdentifier ?? ""))

                case .cancelled:
                    return .cancelled

                case .pending:
                    return .pending

                case .fails:
                    throw DomainError.noNetwork
                }
            }
        )
    }

    var entitlementInfo: EntitlementInfo? {
        setup.subscribedProductIdentifier.map { Self.activeInfo(productIdentifier: $0) }
    }

    static let freeInfo = EntitlementInfo(isActive: false, productIdentifier: "", expirationDate: nil, willRenew: false)

    static func activeInfo(productIdentifier: String) -> EntitlementInfo {
        EntitlementInfo(isActive: true, productIdentifier: productIdentifier, expirationDate: nil, willRenew: true)
    }

}
