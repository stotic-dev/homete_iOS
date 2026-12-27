//
//  AnalyticsEvent.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/09.
//

public struct AnalyticsEvent: Equatable {

    public let name: String
    public let parameters: [String: String]
    /// 数値で送るパラメータ
    ///
    /// GA4のカスタム指標として平均・合計を集計したい値（件数など）は、文字列ではなく数値で送る。
    /// 文字列で送るとカスタムディメンションとしてしか扱えず、集計できないため。
    public let numericParameters: [String: Int]

    public init(name: String, parameters: [String: String], numericParameters: [String: Int] = [:]) {
        self.name = name
        self.parameters = parameters
        self.numericParameters = numericParameters
    }

}

public extension AnalyticsEvent {

    /// - Parameter method: どの方法でサインインしたか。匿名で始めた人とAppleでログインした人を分けて見るために送る
    static func login(isSuccess: Bool, method: LoginMethod = .apple) -> Self {
        .init(
            name: "login",
            parameters: [
                "result": isSuccess ? "success" : "failure",
                "method": method.rawValue,
            ]
        )
    }

    /// Sign in with AppleがFirebaseへのサインインに進む前に、キャンセル・失敗したとき
    /// - Note: キャンセルは`result: cancel`、それ以外は`result: failure`に失敗の種類（`kind`）を付けて送る。
    ///         Firebaseへのサインインの失敗（`login(isSuccess: false)`）には`kind`を付けないので、`kind`の有無で切り分けられる
    static func login(signInWithAppleFailure failure: SignInWithAppleFailure) -> Self {
        var parameters = ["method": LoginMethod.apple.rawValue]
        switch failure {
        case .canceled:
            parameters["result"] = "cancel"

        case let .failed(reason):
            parameters["result"] = "failure"
            parameters["kind"] = reason.analyticsValue
        }
        return .init(name: "login", parameters: parameters)
    }

    static func logout() -> Self {
        .init(
            name: "logout",
            parameters: [:]
        )
    }

    static func deleteAccount() -> Self {
        .init(
            name: "delete_account",
            parameters: [:]
        )
    }

    /// 匿名のアカウントをAppleアカウントと連携する行動
    /// - Note: 起点と結果を`entry` / `result`パラメータで区別する。意図は`AccountLinkAnalyticsAction`を参照
    static func accountLink(_ action: AccountLinkAnalyticsAction) -> Self {
        .init(
            name: "account_link",
            parameters: action.parameters
        )
    }

    /// オンボーディング中の行動
    /// - Note: 行動ごとにイベント名を増やさず、`step` / `action` / `result` パラメータで区別する。
    ///         意図は`OnboardingAnalyticsAction`を参照
    static func onboarding(_ action: OnboardingAnalyticsAction) -> Self {
        .init(
            name: "onboarding",
            parameters: action.parameters
        )
    }

    /// 画面の表示
    /// - Note: GA4の予約イベント名`screen_view`と予約パラメータ`screen_name`・`screen_class`を使う。
    ///         SwiftUIのみで構成しているため自動収集の`screen_view`は機能せず、全画面から手動で送信する。
    ///         `screen_class`を省くとSDKが前面の`UIHostingController`のクラス名（数百文字）を入れ、上限の100文字を超えて
    ///         画面のパラメータごと捨てられ、BigQueryの`firebase_screen`が空になる。そのため短い値を必ず明示する
    static func screenView(_ screen: AppScreen) -> Self {
        .init(
            name: "screen_view",
            parameters: [
                "screen_name": screen.screenName,
                "screen_class": screen.screenName,
            ]
        )
    }

    /// 招待リンクに関する行動
    /// - Note: 行動ごとにイベント名を増やさず、`action` / `result` パラメータで区別する。
    ///         意図は`CohabitantInvitationAnalyticsAction`を参照
    static func cohabitantInvitation(_ action: CohabitantInvitationAnalyticsAction) -> Self {
        .init(
            name: "cohabitant_invitation",
            parameters: action.parameters
        )
    }

    /// 家事に関する行動
    /// - Note: 行動ごとにイベント名を増やさず、`action` / `step` / `result` パラメータで区別する。
    ///         意図は`HouseworkAnalyticsAction`を参照
    /// - Parameter itemCount: 複数選択の一括操作でまとめて書き込んだ家事の件数。1件ずつの操作では渡さない
    static func housework(_ action: HouseworkAnalyticsAction, itemCount: Int? = nil) -> Self {
        .init(
            name: "housework",
            parameters: action.parameters,
            numericParameters: itemCount.map { ["item_count": $0] } ?? [:]
        )
    }

    /// 家事のお願いに関する行動
    /// - Note: 意図は`HouseworkRequestAnalyticsAction`を参照
    /// - Parameter itemCount: まとめてお願い・取り下げた家事の件数。1件ずつの操作では渡さない
    static func houseworkRequest(_ action: HouseworkRequestAnalyticsAction, itemCount: Int? = nil) -> Self {
        .init(
            name: "housework_request",
            parameters: action.parameters,
            numericParameters: itemCount.map { ["item_count": $0] } ?? [:]
        )
    }

    /// 家事テンプレートに関する行動
    /// - Note: 行動ごとにイベント名を増やさず、`action` / `result` パラメータで区別する。
    ///         意図は`HouseworkTemplateAnalyticsAction`を参照
    static func houseworkTemplate(_ action: HouseworkTemplateAnalyticsAction) -> Self {
        .init(
            name: "housework_template",
            parameters: action.parameters
        )
    }

    /// いつもの家事に関する行動
    /// - Note: 行動ごとにイベント名を増やさず、`action` / `step` / `result` パラメータで区別する。
    ///         意図は`FrequentHouseworkAnalyticsAction`を参照
    static func frequentHousework(_ action: FrequentHouseworkAnalyticsAction) -> Self {
        .init(
            name: "frequent_housework",
            parameters: action.parameters
        )
    }

    /// 同居人グループ作成フローの進捗に関する行動
    /// - Note: 行動ごとにイベント名を増やさず、`method` / `action` / `result` パラメータで区別する。
    ///         意図は`CohabitantRegistrationAnalyticsAction`を参照
    static func cohabitantRegistration(_ action: CohabitantRegistrationAnalyticsAction) -> Self {
        .init(
            name: "cohabitant_registration",
            parameters: action.parameters
        )
    }

    /// グループ登録の直後に出すチュートリアルに関する行動
    /// - Note: 行動ごとにイベント名を増やさず、`action` / `step` パラメータで区別する。
    ///         意図は`RegistrationTutorialAnalyticsAction`を参照
    static func registrationTutorial(_ action: RegistrationTutorialAnalyticsAction) -> Self {
        .init(
            name: "registration_tutorial",
            parameters: action.parameters
        )
    }

    /// ありがとうを促すLive Activityに関する行動
    /// - Note: 行動は`action`パラメータで区別する。意図は`ThanksLiveActivityAnalyticsAction`を参照
    static func thanksLiveActivity(_ action: ThanksLiveActivityAnalyticsAction) -> Self {
        .init(
            name: "thanks_live_activity",
            parameters: action.parameters
        )
    }

    /// 画面を初めて開いたときに出すチュートリアルに関する行動
    /// - Note: 画面や行動ごとにイベント名を増やさず、`screen` / `action` / `step` パラメータで区別する。
    ///         意図は`ScreenTutorialAnalyticsAction`を参照
    static func screenTutorial(_ action: ScreenTutorialAnalyticsAction) -> Self {
        .init(
            name: "screen_tutorial",
            parameters: action.parameters
        )
    }

    /// プッシュ通知の権限リクエストに関する行動
    /// - Note: 行動ごとにイベント名を増やさず、`step` / `action` / `result` パラメータで区別する。
    ///         意図は`NotificationPermissionAnalyticsAction`を参照
    static func notificationPermission(_ action: NotificationPermissionAnalyticsAction) -> Self {
        .init(
            name: "notification_permission",
            parameters: action.parameters
        )
    }

    /// 広告に関する行動
    /// - Note: 現状「広告を非表示にする」リンクのタップのみのため、行動ごとのenumは持たず`step`だけで区別する
    static func advertisement(step: AdvertisementAnalyticsStep) -> Self {
        .init(
            name: "advertisement",
            parameters: ["action": "remove_ads_link_tapped", "step": step.rawValue]
        )
    }

    /// アプリの評価をリクエストした
    /// - Note: `requestReview`はダイアログを実際に出したかを返さないため、「出した」ではなく「リクエストした」を表す。
    ///         行動は1種類だけなので、行動ごとのenumは持たず`trigger`だけで区別する
    static func appReview(trigger: AppReviewTrigger) -> Self {
        .init(
            name: "app_review",
            parameters: ["trigger": trigger.rawValue]
        )
    }

    /// 契約中プランの管理に関する行動
    /// - Note: 行動ごとにイベント名を増やさず、`action` / `result` パラメータで区別する。
    ///         意図は`SubscriptionAnalyticsAction`を参照
    static func subscription(_ action: SubscriptionAnalyticsAction) -> Self {
        .init(
            name: "subscription",
            parameters: action.parameters
        )
    }

    /// Paywallの表示・クローズに関する行動
    /// - Note: 行動ごとにイベント名を増やさず、`step` / `action` / `result` パラメータで区別する。
    ///         意図は`PaywallAnalyticsAction`を参照
    static func paywall(_ action: PaywallAnalyticsAction) -> Self {
        .init(
            name: "paywall",
            parameters: action.parameters
        )
    }

    /// ねぎらいのコメントに関する行動
    /// - Note: 行動ごとにイベント名を増やさず、`action` / `kind` / `step` パラメータで区別する。
    ///         意図は`EncouragementCommentAnalyticsAction`を参照
    static func encouragementComment(_ action: EncouragementCommentAnalyticsAction) -> Self {
        .init(
            name: "encouragement_comment",
            parameters: action.parameters
        )
    }

    /// App Intent（Siri・Spotlight・ショートカットApp）を実行した
    /// - Note: Intentごとにイベント名を増やさず、どのIntentかを`action`、結果を`result`パラメータで区別する。
    ///         家事の完了・ありがとうは`housework`イベント（`step=app_intent`）も送るが、こちらはアプリの外の入口の使われ方を見るためのもの
    static func appIntent(_ intent: AppIntentAnalyticsIntent, result: AppIntentAnalyticsResult) -> Self {
        .init(
            name: "app_intent",
            parameters: ["action": intent.rawValue, "result": result.rawValue]
        )
    }

}
