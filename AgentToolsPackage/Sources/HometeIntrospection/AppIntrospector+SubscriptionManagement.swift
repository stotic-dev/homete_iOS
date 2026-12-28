//
//  AppIntrospector+SubscriptionManagement.swift
//  AgentToolsPackage
//

import HometeAppCore

/// サブスクリプション管理の画面の操作
extension AppIntrospector {

    static let subscriptionManagementActionNames: Set<String> = [
        "changePlan", "restorePurchases", "manageSubscription", "closeAlert", "closePaywall",
    ]

    func subscriptionManagementSnapshot(
        _ host: any SubscriptionManagementHosting,
        actions: [ActionDescriptor]
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: currentScreen,
            availableActions: actions,
            subscriptionManagement: SubscriptionManagementSnapshot(host)
        )
    }

    func subscriptionManagementScreen(_ host: any SubscriptionManagementHosting) -> ScreenName {
        host.subscriptionManagement.state.isPresentedPaywall ? .subscriptionManagementPaywall : .subscriptionManagement
    }

    func subscriptionManagementActions(_ host: any SubscriptionManagementHosting) -> [AvailableAction] {
        let viewModel = host.subscriptionManagement
        let state = viewModel.state
        // 復元・OSの画面を開く途中は、全画面の通信中の表示で何も押せない
        if state.isProcessing {
            return []
        }
        // プランの一覧の中身はペイウォールのシナリオ（paywall-plan-change）で動かす
        if state.isPresentedPaywall {
            return [AvailableAction("closePaywall", summary: "プランの一覧（ペイウォール）を閉じる") { _ in
                viewModel.send(.paywallDismissed)
            }]
        }
        if state.restoreResult != nil {
            return [AvailableAction("closeAlert", summary: "復元の結果のアラートで「OK」を押す") { _ in
                viewModel.send(.restoreResultDismissed)
            }]
        }
        return [
            AvailableAction("changePlan", summary: "「プランを変更」を押す（プランの一覧を全画面で出す）") { _ in
                viewModel.send(.changePlanTapped)
            },
            AvailableAction("restorePurchases", summary: "「購入を復元」を押す") { _ in
                viewModel.send(.restorePurchasesTapped)
            },
            AvailableAction("manageSubscription", summary: "「解約・管理」を押す（OSのサブスクリプション管理の画面を開く）") { _ in
                viewModel.send(.manageSubscriptionTapped)
            },
        ]
    }

}

@MainActor
public extension AgentSession.Root {

    /// サブスクリプション管理の画面（設定からpushで開いた状態）
    static func subscriptionManagement(_ host: any SubscriptionManagementHosting) -> Self {
        Self(
            screen: { $0.subscriptionManagementScreen(host) },
            snapshot: { $0.subscriptionManagementSnapshot(host, actions: $1) },
            actions: { $0.subscriptionManagementActions(host) },
            // 復元の結果のアラート・プランの一覧・全画面の通信中の表示を出している間は、戻るボタンを押せない
            canGoBack: { _ in
                let state = host.subscriptionManagement.state
                return !state.isProcessing && !state.isPresentedPaywall && state.restoreResult == nil
            }
        )
    }

}
