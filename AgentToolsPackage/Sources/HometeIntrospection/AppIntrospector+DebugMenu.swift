//
//  AppIntrospector+DebugMenu.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// 設定画面のデバッグメニューの操作
extension AppIntrospector {

    static let debugMenuActionNames: Set<String> = [
        "openOnboarding", "openPaywall", "openCohabitantRegistration", "closeCover",
        "startRegistrationTutorial", "resetScreenTutorials", "startLiveActivity", "endLiveActivity",
        "prepareAppReview", "resetAppReview", "revoke", "revokeAndRefresh",
        "resetAllData", "confirmReset", "cancel", "closeAlert",
    ]

    func debugMenuScreen(_ host: any DebugMenuHosting) -> ScreenName {
        host.debugMenu.state.cover == nil ? .debugMenu : .debugMenuFullScreen
    }

    func debugMenuActions(_ host: any DebugMenuHosting) -> [AvailableAction] {
        let debugMenu = host.debugMenu
        let state = debugMenu.state
        // 退会してデータを消している途中は、全画面の通信中の表示で何も押せない
        if state.isResetting {
            return []
        }
        if state.cover != nil {
            return [AvailableAction("closeCover", summary: "全画面で出した画面を閉じる") { _ in
                debugMenu.send(.coverDismissed)
            }]
        }
        if let alert = state.alert {
            return debugMenuAlertActions(alert, debugMenu: debugMenu)
        }
        return debugMenuCoverActions(debugMenu) + debugMenuDeviceActions(debugMenu) + debugMenuAccountActions(debugMenu)
    }

}

private extension AppIntrospector {

    static let appReviewTriggers: [AppReviewTrigger] = [.purchase, .thanksCount, .thanksAfterTwoWeeks]

    func debugMenuAlertActions(_ alert: DebugMenuViewModel.Alert, debugMenu: DebugMenuViewModel) -> [AvailableAction] {
        guard alert == .resetConfirm else {
            return [AvailableAction("closeAlert", summary: "アラートで「OK」を押す") { _ in debugMenu.send(.alertDismissed) }]
        }
        return [
            AvailableAction("confirmReset", summary: "退会の確認で「消す」を押す") { _ in debugMenu.send(.resetConfirmed) },
            AvailableAction("cancel", summary: "退会の確認を閉じる") { _ in debugMenu.send(.alertDismissed) },
        ]
    }

    func debugMenuCoverActions(_ debugMenu: DebugMenuViewModel) -> [AvailableAction] {
        [
            AvailableAction("openOnboarding", summary: "「アカウント登録からPaywallまでを表示」を押す") { _ in
                debugMenu.send(.coverTapped(.onboarding))
            },
            AvailableAction("openCohabitantRegistration", summary: "「P2P登録を試す」を押す") { _ in
                debugMenu.send(.coverTapped(.cohabitantRegistration))
            },
            AvailableAction("openPaywall", summary: "「Paywallを表示」を押す") { _ in
                debugMenu.send(.coverTapped(.paywall))
            },
        ]
    }

    func debugMenuDeviceActions(_ debugMenu: DebugMenuViewModel) -> [AvailableAction] {
        let triggers = Self.appReviewTriggers.map(\.rawValue)
        return [
            AvailableAction("startRegistrationTutorial", summary: "「グループ登録直後のチュートリアルを表示」を押す") { _ in
                debugMenu.send(.registrationTutorialTapped)
            },
            AvailableAction("resetScreenTutorials", summary: "「画面ごとのチュートリアルの記録を消す」を押す") { _ in
                debugMenu.send(.resetScreenTutorialsTapped)
            },
            AvailableAction("startLiveActivity", summary: "「ありがとうを促すLive Activityを開始」を押す") { _ in
                debugMenu.send(.startLiveActivityTapped)
            },
            AvailableAction("endLiveActivity", summary: "「表示中のLive Activityを終了」を押す") { _ in
                debugMenu.send(.endLiveActivityTapped)
            },
            AvailableAction(
                "prepareAppReview",
                summary: "アプリの評価を出せる状態にするボタンを押す（trigger は \(triggers.joined(separator: "・"))）",
                arguments: ["trigger"]
            ) { arguments throws(IntrospectionError) in
                guard let trigger = AppReviewTrigger(rawValue: arguments["trigger", default: ""]) else {
                    throw IntrospectionError(code: .invalidArguments, message: "trigger は \(triggers) のどれかです")
                }
                debugMenu.send(.prepareAppReviewTapped(trigger))
            },
            AvailableAction("resetAppReview", summary: "アプリの評価の「記録をリセット」を押す") { _ in
                debugMenu.send(.resetAppReviewTapped)
            },
        ]
    }

    func debugMenuAccountActions(_ debugMenu: DebugMenuViewModel) -> [AvailableAction] {
        [
            AvailableAction("revoke", summary: "「失効させる（アプリはこのまま）」を押す") { _ in
                debugMenu.send(.revokeTapped)
            },
            AvailableAction("revokeAndRefresh", summary: "「失効させて、すぐにトークンを取り直す」を押す") { _ in
                debugMenu.send(.revokeAndRefreshTapped)
            },
            AvailableAction("resetAllData", summary: "「退会して、はじめから試す」を押す（確認のアラートを出す）") { _ in
                debugMenu.send(.resetAllDataTapped)
            },
        ]
    }

}
