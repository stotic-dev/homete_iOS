//
//  AppIntrospector+Paywall.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

extension AppIntrospector {

    static let paywallActionNames: Set<String> = [
        "openPaywall", "selectPackage", "purchase", "restore", "retry", "closeAlert",
    ]

    func paywallSnapshot(_ host: any PaywallHosting, actions: [ActionDescriptor]) -> AppSnapshot {
        AppSnapshot(
            currentScreen: currentScreen,
            availableActions: actions,
            paywallHost: PaywallHostSnapshot(host),
            paywall: host.paywall.map(PaywallSnapshot.init)
        )
    }

    func paywallScreen(_ host: any PaywallHosting) -> ScreenName {
        host.paywall == nil ? .paywallHost : .paywall
    }

    func paywallHostActions(_ host: any PaywallHosting) -> [AvailableAction] {
        guard let paywall = host.paywall else {
            return [
                AvailableAction("openPaywall", summary: "プレミアムプランの案内を押す（ペイウォールを全画面で出す）") { _ in
                    host.openPaywall()
                },
            ]
        }
        return paywallActions(paywall)
    }

}

private extension AppIntrospector {

    /// ペイウォールの操作
    ///
    /// 全画面で出すので、下へのスワイプでは閉じられない。購入・復元の途中は全画面の通信中の表示で、何も操作できない
    func paywallActions(_ paywall: PaywallViewModel) -> [AvailableAction] {
        let state = paywall.state
        if state.isProcessing {
            return []
        }
        if state.alert != nil {
            return [
                AvailableAction("closeAlert", summary: "アラートの「OK」を押す") { _ in
                    paywall.send(.alertDismissed)
                },
            ]
        }
        let close = AvailableAction("close", summary: "閉じるボタンを押す") { _ in
            paywall.send(.closeTapped)
        }
        switch state.phase {
        case .loading, .completed:
            return [close]

        case .loadFailed:
            return [
                AvailableAction("retry", summary: "「もう一度試す」を押す（プランの一覧を取得し直す）") { _ in
                    paywall.send(.retryTapped)
                },
                close,
            ]

        case let .loaded(offering):
            return loadedActions(paywall, offering: offering) + [close]
        }
    }

    func loadedActions(_ paywall: PaywallViewModel, offering: PurchaseOffering) -> [AvailableAction] {
        var actions = [AvailableAction]()
        // 契約中のプランは押せない
        if offering.packages.contains(where: { $0.productIdentifier != paywall.subscribedProductIdentifier }) {
            actions.append(AvailableAction(
                "selectPackage",
                summary: "プランを押して選ぶ（id: プランのID。契約中のプランは選べない）",
                arguments: ["id"]
            ) { arguments in
                let packageId = arguments["id", default: ""]
                guard offering.packages.contains(where: {
                    $0.id == packageId && $0.productIdentifier != paywall.subscribedProductIdentifier
                }) else { return }
                paywall.send(.packageSelected(packageId))
            })
        }
        if paywall.state.selectedPackageId != nil {
            actions.append(AvailableAction("purchase", summary: "購入のボタンを押す（選んでいるプランを購入する）") { _ in
                paywall.send(.purchaseTapped)
            })
        }
        actions.append(AvailableAction("restore", summary: "「購入を復元」を押す") { _ in
            paywall.send(.restoreTapped)
        })
        return actions
    }

}

@MainActor
public extension AgentSession.Root {

    /// ペイウォールを開く元の画面
    static func paywall(_ host: any PaywallHosting) -> Self {
        Self(
            screen: { $0.paywallScreen(host) },
            snapshot: { $0.paywallSnapshot(host, actions: $1) },
            actions: { $0.paywallHostActions(host) }
        )
    }

}
