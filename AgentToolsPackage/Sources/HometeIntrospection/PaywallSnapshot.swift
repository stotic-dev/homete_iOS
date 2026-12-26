//
//  PaywallSnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// ペイウォールを開く元の画面（代役）
public struct PaywallHostSnapshot: Codable, Equatable, Sendable {

    public var isPremium: Bool
    /// 契約中のプランのプロダクトID。契約していなければ`nil`
    public var productIdentifier: String?

    public init(isPremium: Bool, productIdentifier: String? = nil) {
        self.isPremium = isPremium
        self.productIdentifier = productIdentifier
    }

    @MainActor
    init(_ host: any PaywallHosting) {
        let info = host.subscriptionStore.entitlementInfo
        let isActive = info?.isActive ?? false
        self.init(isPremium: isActive, productIdentifier: isActive ? info?.productIdentifier : nil)
    }

}

/// ペイウォール
public struct PaywallSnapshot: Codable, Equatable, Sendable {

    public struct Package: Codable, Equatable, Sendable {

        /// 購入するときに指定するID
        public var id: String
        public var productIdentifier: String
        /// `monthly`・`yearly`・`unknown`
        public var period: String
        public var price: String
        public var pricePerMonth: String?
        /// 契約中のプランか。契約中のプランは選べない
        public var isSubscribed: Bool

        public init(
            id: String,
            productIdentifier: String,
            period: String,
            price: String,
            pricePerMonth: String? = nil,
            isSubscribed: Bool = false
        ) {
            self.id = id
            self.productIdentifier = productIdentifier
            self.period = period
            self.price = price
            self.pricePerMonth = pricePerMonth
            self.isSubscribed = isSubscribed
        }

    }

    /// `loading`・`loaded`・`loadFailed`・`completed`
    public var phase: String
    /// プランの一覧（並べた順）。取得し終えていなければ空
    public var packages: [Package]
    public var selectedPackageId: String?
    /// 出しているアラート（`PaywallAlert`の名前）
    public var alert: String?
    /// 購入・復元の途中か。途中は全画面の通信中の表示で操作できない
    public var isProcessing: Bool

    public init(
        phase: String,
        packages: [Package] = [],
        selectedPackageId: String? = nil,
        alert: String? = nil,
        isProcessing: Bool = false
    ) {
        self.phase = phase
        self.packages = packages
        self.selectedPackageId = selectedPackageId
        self.alert = alert
        self.isProcessing = isProcessing
    }

    @MainActor
    init(_ viewModel: PaywallViewModel) {
        let state = viewModel.state
        let packages: [Package] = if case let .loaded(offering) = state.phase {
            offering.packages.map { package in
                Package(
                    id: package.id,
                    productIdentifier: package.productIdentifier,
                    period: SnapshotName.subscriptionPeriod(package.period),
                    price: package.localizedPrice,
                    pricePerMonth: package.localizedPricePerMonth,
                    isSubscribed: package.productIdentifier == viewModel.subscribedProductIdentifier
                )
            }
        } else {
            []
        }
        self.init(
            phase: SnapshotName.paywallPhase(state.phase),
            packages: packages,
            selectedPackageId: state.selectedPackageId,
            alert: state.alert.map(SnapshotName.paywallAlert),
            isProcessing: state.isProcessing
        )
    }

}

extension SnapshotName {

    static func paywallPhase(_ phase: PaywallPhase) -> String {
        switch phase {
        case .loading:
            "loading"

        case .loaded:
            "loaded"

        case .loadFailed:
            "loadFailed"

        case .completed:
            "completed"
        }
    }

    static func paywallAlert(_ alert: PaywallAlert) -> String {
        switch alert {
        case .purchaseFailed:
            "purchaseFailed"

        case .purchasePending:
            "purchasePending"

        case .restoreNotFound:
            "restoreNotFound"

        case .restoreFailed:
            "restoreFailed"
        }
    }

    static func subscriptionPeriod(_ period: SubscriptionPeriod) -> String {
        switch period {
        case .monthly:
            "monthly"

        case .yearly:
            "yearly"

        case .unknown:
            "unknown"
        }
    }

}
