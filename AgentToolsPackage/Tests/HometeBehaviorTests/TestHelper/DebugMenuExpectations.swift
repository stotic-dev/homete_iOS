//
//  DebugMenuExpectations.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport

/// デバッグメニューの行動テストで使う、期待する値
enum DebugMenuExpectations {

    static let openOnboarding = ActionDescriptor(
        name: "openOnboarding",
        summary: "「アカウント登録からPaywallまでを表示」を押す"
    )
    static let openCohabitantRegistration = ActionDescriptor(
        name: "openCohabitantRegistration",
        summary: "「P2P登録を試す」を押す"
    )
    static let openPaywall = ActionDescriptor(name: "openPaywall", summary: "「Paywallを表示」を押す")
    static let startRegistrationTutorial = ActionDescriptor(
        name: "startRegistrationTutorial",
        summary: "「グループ登録直後のチュートリアルを表示」を押す"
    )
    static let resetScreenTutorials = ActionDescriptor(
        name: "resetScreenTutorials",
        summary: "「画面ごとのチュートリアルの記録を消す」を押す"
    )
    static let startLiveActivity = ActionDescriptor(
        name: "startLiveActivity",
        summary: "「ありがとうを促すLive Activityを開始」を押す"
    )
    static let endLiveActivity = ActionDescriptor(name: "endLiveActivity", summary: "「表示中のLive Activityを終了」を押す")
    static let prepareAppReview = ActionDescriptor(
        name: "prepareAppReview",
        summary: "アプリの評価を出せる状態にするボタンを押す（trigger は purchase・thanks_count・thanks_after_two_weeks）",
        arguments: ["trigger"]
    )
    static let resetAppReview = ActionDescriptor(name: "resetAppReview", summary: "アプリの評価の「記録をリセット」を押す")
    static let revoke = ActionDescriptor(name: "revoke", summary: "「失効させる（アプリはこのまま）」を押す")
    static let revokeAndRefresh = ActionDescriptor(
        name: "revokeAndRefresh",
        summary: "「失効させて、すぐにトークンを取り直す」を押す"
    )
    static let resetAllData = ActionDescriptor(
        name: "resetAllData",
        summary: "「退会して、はじめから試す」を押す（確認のアラートを出す）"
    )
    static let closeCover = ActionDescriptor(name: "closeCover", summary: "全画面で出した画面を閉じる")
    static let closeAlert = ActionDescriptor(name: "closeAlert", summary: "アラートで「OK」を押す")
    static let confirmReset = ActionDescriptor(name: "confirmReset", summary: "退会の確認で「消す」を押す")
    static let cancel = ActionDescriptor(name: "cancel", summary: "退会の確認を閉じる")

    static let menuActions = [
        openOnboarding, openCohabitantRegistration, openPaywall,
        startRegistrationTutorial, resetScreenTutorials, startLiveActivity, endLiveActivity,
        prepareAppReview, resetAppReview,
        revoke, revokeAndRefresh, resetAllData,
    ]

    /// 使い始めて5日、ありがとうを3回受け取り、課金のきっかけを使い済みの記録
    static let savedAppReview = DebugMenuSnapshot.AppReview(
        receivedThanksCount: 3,
        usedDays: 5,
        requestedTriggers: ["purchase"],
        hasRequested: true
    )

    static func menuScreen(
        _ debugMenu: DebugMenuSnapshot = .init(appReview: savedAppReview),
        actions: [ActionDescriptor] = menuActions
    ) -> AppSnapshot {
        AppSnapshot(currentScreen: .debugMenu, availableActions: actions, debugMenu: debugMenu)
    }

    static func alertScreen(
        _ alert: String,
        message: String? = nil,
        effects: DebugMenuSnapshot.Effects = .init(),
        actions: [ActionDescriptor] = [closeAlert]
    ) -> AppSnapshot {
        menuScreen(
            .init(alert: alert, alertMessage: message, appReview: savedAppReview, effects: effects),
            actions: actions
        )
    }

}
