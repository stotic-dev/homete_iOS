//
//  SubscriptionManagementSnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// サブスクリプション管理の画面
public struct SubscriptionManagementSnapshot: Codable, Equatable, Sendable {

    /// 契約中のプラン（`free`・`monthly`・`yearly`・`unknown`）
    public var plan: String
    /// 自動更新するか
    public var willRenew: Bool
    /// プランの一覧（ペイウォール）を全画面で出しているか
    public var isPresentedPaywall: Bool
    /// プランの一覧を、プランの変更として出すか
    public var isPlanChange: Bool
    /// 出している復元の結果のアラート（`restored`・`notFound`・`failed`）
    public var restoreResult: String?
    public var isProcessing: Bool
    /// OSのサブスクリプション管理の画面を開いた回数
    public var openedManageSubscriptionsCount: Int

    public init(
        plan: String,
        willRenew: Bool,
        isPlanChange: Bool,
        isPresentedPaywall: Bool = false,
        restoreResult: String? = nil,
        isProcessing: Bool = false,
        openedManageSubscriptionsCount: Int = 0
    ) {
        self.plan = plan
        self.willRenew = willRenew
        self.isPresentedPaywall = isPresentedPaywall
        self.isPlanChange = isPlanChange
        self.restoreResult = restoreResult
        self.isProcessing = isProcessing
        self.openedManageSubscriptionsCount = openedManageSubscriptionsCount
    }

    @MainActor
    init(_ host: any SubscriptionManagementHosting) {
        let viewModel = host.subscriptionManagement
        let state = viewModel.state
        self.init(
            plan: SnapshotName.subscriptionPlan(viewModel.plan),
            willRenew: viewModel.plan.willAutoRenew,
            isPlanChange: viewModel.isPlanChange,
            isPresentedPaywall: state.isPresentedPaywall,
            restoreResult: state.restoreResult.map { "\($0)" },
            isProcessing: state.isProcessing,
            openedManageSubscriptionsCount: host.openedManageSubscriptionsCount
        )
    }

}

extension SnapshotName {

    static func subscriptionPlan(_ plan: SubscriptionPlan) -> String {
        switch plan {
        case .free:
            "free"

        case let .subscription(period, _, _):
            "\(period)"
        }
    }

}
