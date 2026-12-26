//
//  OnboardingExpectations.swift
//  AgentToolsPackage
//

import HometeIntrospection

/// オンボーディングの行動テストで期待する操作と画面
enum OnboardingExpectations {

    static let register = ActionDescriptor(
        name: "register",
        summary: "ニックネームを入力して「次へ」を押す（name）",
        arguments: ["name"]
    )
    static let invite = ActionDescriptor(name: "invite", summary: "「招待リンクを送る」を押す（招待を発行して共有シートを出す）")
    static let sentInvitation = ActionDescriptor(name: "sentInvitation", summary: "送れたかの確認で「送った」を押す")
    static let nextAfterShare = ActionDescriptor(name: "nextAfterShare", summary: "送ったことを伝える表示の「次へ」を押す")
    static let finishShare = ActionDescriptor(
        name: "finishShare",
        summary: "共有シートを閉じる（result: completed（共有を完了した）・canceled（完了したと分からない））",
        arguments: ["result"]
    )
    static let closeCohabitantRegistration = ActionDescriptor(
        name: "closeCohabitantRegistration",
        summary: "P2Pでの登録画面（代役）を閉じる（result: registered（登録した）・canceled）",
        arguments: ["result"]
    )
    static let closeCohabitantJoin = ActionDescriptor(
        name: "closeCohabitantJoin",
        summary: "招待への参加確認（代役）を閉じる（result: joined（参加した）・declined（断った））",
        arguments: ["result"]
    )
    static let closePaywall = ActionDescriptor(
        name: "closePaywall",
        summary: "Paywall（代役）を閉じる。購入したかに関わらず次へ進む"
    )

    /// パートナー登録で、リンクでの招待以外の選択肢
    static let otherChoices = [
        ActionDescriptor(name: "nearby", summary: "「パートナーが隣にいる」を押す（P2Pでの登録画面を出す）"),
        ActionDescriptor(name: "invited", summary: "「招待リンクを受け取った」を押す（クリップボードの招待リンクを読む）"),
        ActionDescriptor(name: "later", summary: "「あとで登録する」を押す"),
    ]

    /// パートナー登録で、何も出していない・招待を送っていないときの操作
    static let partnerChoices = [invite] + otherChoices

    static let premiumActions = [
        ActionDescriptor(name: "showPaywall", summary: "「プランを見る」を押す（Paywallを出す）"),
        ActionDescriptor(name: "skipPremium", summary: "「あとで」を押す"),
    ]

    static let notificationActions = [
        ActionDescriptor(name: "enableNotification", summary: "「通知をオンにする」を押す（権限をリクエストする）"),
        ActionDescriptor(name: "skipNotification", summary: "「あとで」を押す"),
    ]

    /// 通知の案内を出し、Apple連携を求めないときのステップの並び
    static let stepsWithoutLink = [
        "registration", "partnerRegistration", "notificationPermission", "premiumIntroduction",
    ]

    /// 匿名のままパートナー登録で行動したときのステップの並び
    static let stepsWithLink = [
        "registration", "partnerRegistration", "accountLink", "notificationPermission", "premiumIntroduction",
    ]

    /// 匿名で始めた（`onboarding`）ときの認証
    static let anonymousAuth = AuthSnapshot(accountId: "anonymous", isAnonymous: true)

    /// オンボーディングの画面。`registeredAccountId`は匿名で始めたときのもの
    static func screen(
        _ currentScreen: ScreenName,
        actions: [ActionDescriptor],
        onboarding: OnboardingSnapshot,
        auth: AuthSnapshot = anonymousAuth,
        registration: OnboardingRegistrationSnapshot? = nil,
        partnerRegistration: PartnerRegistrationSnapshot? = nil,
        accountLink: AccountLinkSnapshot? = nil,
        premiumIntroduction: PremiumIntroductionSnapshot? = nil,
        notification: OnboardingNotificationSnapshot? = nil
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: currentScreen,
            availableActions: actions,
            auth: auth,
            accountLink: accountLink,
            onboarding: onboarding,
            onboardingRegistration: registration,
            partnerRegistration: partnerRegistration,
            premiumIntroduction: premiumIntroduction,
            onboardingNotification: notification
        )
    }

}
