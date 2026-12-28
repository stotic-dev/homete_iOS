// swiftlint:disable file_length
//
//  AnalyticsEventTest.swift
//  hometeTests
//

// swiftlint:disable file_length

@testable import HometeDomain
import Testing

// swiftlint:disable:next type_body_length
struct AnalyticsEventTest {

    @Test(
        "認証結果を、真偽値の文字列ではなくsuccess/failureのresultパラメータを持つloginイベントに変換する",
        arguments: [
            (true, ["result": "success", "method": "apple"]),
            (false, ["result": "failure", "method": "apple"]),
        ]
    )
    func login(isSuccess: Bool, expectedParameters: [String: String]) {
        let actual = AnalyticsEvent.login(isSuccess: isSuccess)

        #expect(actual == AnalyticsEvent(name: "login", parameters: expectedParameters))
    }

    @Test("匿名でのサインインは、methodパラメータをanonymousにしたloginイベントに変換する")
    func login_anonymous() {
        let actual = AnalyticsEvent.login(isSuccess: true, method: .anonymous)

        #expect(actual == AnalyticsEvent(name: "login", parameters: ["result": "success", "method": "anonymous"]))
    }

    @Test(
        "Sign in with Appleのシートで失敗したら、失敗の種類をkindに持つresult: failureのloginイベントに変換する",
        arguments: [
            (SignInWithAppleFailureReason.unknown, "unknown"),
            (.invalidResponse, "invalid_response"),
            (.notHandled, "not_handled"),
            (.failed, "failed"),
            (.notInteractive, "not_interactive"),
            (.otherCode(1006), "code_1006"),
            (.otherError, "other_error"),
            (.invalidCredential, "invalid_credential"),
        ]
    )
    func login_signInWithAppleFailed(reason: SignInWithAppleFailureReason, expectedKind: String) {
        let actual = AnalyticsEvent.login(signInWithAppleFailure: .failed(reason))

        let expected = AnalyticsEvent(
            name: "login",
            parameters: ["result": "failure", "method": "apple", "kind": expectedKind]
        )
        #expect(actual == expected)
    }

    @Test("Sign in with Appleのシートを閉じたら、kindを持たないresult: cancelのloginイベントに変換する")
    func login_signInWithAppleCanceled() {
        let actual = AnalyticsEvent.login(signInWithAppleFailure: .canceled)

        #expect(actual == AnalyticsEvent(name: "login", parameters: ["result": "cancel", "method": "apple"]))
    }

    @Test(
        "Apple連携の起点と結果を、entry/resultのパラメータを持つaccount_linkイベントに変換する",
        arguments: [
            (
                AccountLinkAnalyticsAction(entry: .required, result: .success),
                ["entry": "required", "result": "success"]
            ),
            (
                AccountLinkAnalyticsAction(entry: .paywall, result: .cancel),
                ["entry": "paywall", "result": "cancel"]
            ),
            (
                AccountLinkAnalyticsAction(entry: .setting, result: .conflictSwitched),
                ["entry": "setting", "result": "conflict_switched"]
            ),
            (
                AccountLinkAnalyticsAction(entry: .onboarding, result: .failure),
                ["entry": "onboarding", "result": "failure"]
            ),
            (
                AccountLinkAnalyticsAction(entry: .todo, result: .success),
                ["entry": "todo", "result": "success"]
            ),
        ]
    )
    func accountLink(action: AccountLinkAnalyticsAction, expectedParameters: [String: String]) {
        let actual = AnalyticsEvent.accountLink(action)

        #expect(actual == AnalyticsEvent(name: "account_link", parameters: expectedParameters))
    }

    @Test(
        "オンボーディング中の行動を、step/actionのパラメータを持つonboardingイベントに変換する",
        arguments: [
            (
                OnboardingAnalyticsAction.premiumIntroductionShown,
                ["step": "premium_introduction", "action": "shown"]
            ),
            (
                OnboardingAnalyticsAction.premiumIntroductionSkipped,
                ["step": "premium_introduction", "action": "skipped"]
            ),
            (
                OnboardingAnalyticsAction.partnerRegistrationSelected(.invite),
                ["step": "partner_registration", "action": "invite"]
            ),
            (
                OnboardingAnalyticsAction.partnerRegistrationSelected(.nearby),
                ["step": "partner_registration", "action": "nearby"]
            ),
            (
                OnboardingAnalyticsAction.partnerRegistrationSelected(.invited),
                ["step": "partner_registration", "action": "invited"]
            ),
            (
                OnboardingAnalyticsAction.partnerRegistrationSelected(.later),
                ["step": "partner_registration", "action": "later"]
            ),
        ]
    )
    func onboarding(action: OnboardingAnalyticsAction, expectedParameters: [String: String]) {
        let actual = AnalyticsEvent.onboarding(action)

        #expect(actual == AnalyticsEvent(name: "onboarding", parameters: expectedParameters))
    }

    @Test(
        "画面の表示を、screen_nameと同じ値のscreen_classを持つscreen_viewイベントに変換する",
        arguments: AppScreen.allCases
    )
    func screenView(screen: AppScreen) {
        let actual = AnalyticsEvent.screenView(screen)

        let expected = AnalyticsEvent(
            name: "screen_view",
            parameters: ["screen_name": screen.rawValue, "screen_class": screen.rawValue]
        )
        #expect(actual == expected)
    }

    @Test(
        "screen_viewのscreen_classは、Firebase Analyticsの上限の100文字以内に収まる",
        arguments: AppScreen.allCases
    )
    func screenViewClassLength(screen: AppScreen) {
        let actual = AnalyticsEvent.screenView(screen).parameters["screen_class"] ?? ""

        #expect(!actual.isEmpty)
        #expect(actual.count <= 100)
    }

    @Test(
        "招待リンクに関する行動を、action/step/resultのパラメータを持つcohabitant_invitationイベントに変換する",
        arguments: [
            (
                CohabitantInvitationAnalyticsAction.issued(screen: .cohabitantRegistration, isSuccess: true),
                ["action": "issue", "step": "cohabitant_registration", "result": "success"]
            ),
            (
                CohabitantInvitationAnalyticsAction.issued(screen: .cohabitantRegistration, isSuccess: false),
                ["action": "issue", "step": "cohabitant_registration", "result": "failure"]
            ),
            (
                CohabitantInvitationAnalyticsAction.issued(screen: .setting, isSuccess: true),
                ["action": "issue", "step": "setting", "result": "success"]
            ),
            (
                CohabitantInvitationAnalyticsAction.issued(screen: .onboarding, isSuccess: true),
                ["action": "issue", "step": "onboarding", "result": "success"]
            ),
            (
                CohabitantInvitationAnalyticsAction.issued(screen: .setting, isSuccess: false),
                ["action": "issue", "step": "setting", "result": "failure"]
            ),
            (
                CohabitantInvitationAnalyticsAction.linkOpened(source: .universalLink),
                ["action": "open", "step": "universal_link"]
            ),
            (
                CohabitantInvitationAnalyticsAction.linkOpened(source: .customScheme),
                ["action": "open", "step": "custom_scheme"]
            ),
            (
                CohabitantInvitationAnalyticsAction.linkOpened(source: .pasteboard),
                ["action": "open", "step": "pasteboard"]
            ),
            (
                CohabitantInvitationAnalyticsAction.pasteboardChecked(isSuggested: true),
                ["action": "pasteboard_check", "result": "suggested"]
            ),
            (
                CohabitantInvitationAnalyticsAction.pasteboardChecked(isSuggested: false),
                ["action": "pasteboard_check", "result": "not_found"]
            ),
            (
                CohabitantInvitationAnalyticsAction.joinSucceeded,
                ["action": "join", "result": "success"]
            ),
            (
                CohabitantInvitationAnalyticsAction.joinAlreadyMember,
                ["action": "join", "result": "already_member"]
            ),
            (
                CohabitantInvitationAnalyticsAction.joinFailed(.invalidLink),
                ["action": "join", "result": "invalid_link"]
            ),
            (
                CohabitantInvitationAnalyticsAction.joinFailed(.expired),
                ["action": "join", "result": "expired"]
            ),
            (
                CohabitantInvitationAnalyticsAction.joinFailed(.alreadyJoined),
                ["action": "join", "result": "already_joined"]
            ),
            (
                CohabitantInvitationAnalyticsAction.joinFailed(.unknown),
                ["action": "join", "result": "failure"]
            ),
        ]
    )
    func cohabitantInvitation(
        action: CohabitantInvitationAnalyticsAction,
        expectedParameters: [String: String]
    ) {
        let actual = AnalyticsEvent.cohabitantInvitation(action)

        #expect(actual == AnalyticsEvent(name: "cohabitant_invitation", parameters: expectedParameters))
    }

    @Test(
        "家事に関する行動を、action/step/executor_type/effort/source/resultのパラメータを持つhouseworkイベントに変換する",
        arguments: [
            (
                HouseworkAnalyticsAction.register(step: .board, source: .frequent, isSuccess: true),
                ["action": "register", "step": "board", "source": "frequent", "result": "success"]
            ),
            (
                HouseworkAnalyticsAction.register(step: .dashboard, source: .manual, isSuccess: false),
                ["action": "register", "step": "dashboard", "source": "manual", "result": "failure"]
            ),
            (
                HouseworkAnalyticsAction.complete(
                    step: .detail,
                    executorType: .ownOnly,
                    effort: .normal,
                    isSuccess: true
                ),
                [
                    "action": "complete",
                    "step": "detail",
                    "executor_type": "self",
                    "effort": "normal",
                    "result": "success",
                ]
            ),
            (
                HouseworkAnalyticsAction.complete(
                    step: .board,
                    executorType: .others,
                    effort: .hard,
                    isSuccess: false
                ),
                [
                    "action": "complete",
                    "step": "board",
                    "executor_type": "others",
                    "effort": "hard",
                    "result": "failure",
                ]
            ),
            (
                HouseworkAnalyticsAction.complete(
                    step: .dashboard,
                    executorType: .shared,
                    effort: .veryHard,
                    isSuccess: true
                ),
                [
                    "action": "complete",
                    "step": "dashboard",
                    "executor_type": "shared",
                    "effort": "very_hard",
                    "result": "success",
                ]
            ),
            (
                HouseworkAnalyticsAction.complete(
                    step: .detail,
                    executorType: .ownOnly,
                    effort: .normal,
                    isSuccess: true,
                    requestRole: .requestee
                ),
                [
                    "action": "complete",
                    "step": "detail",
                    "executor_type": "self",
                    "effort": "normal",
                    "role": "requestee",
                    "result": "success",
                ]
            ),
            (
                HouseworkAnalyticsAction.redo(step: .detail, isSuccess: true),
                ["action": "redo", "step": "detail", "result": "success"]
            ),
            (
                HouseworkAnalyticsAction.redo(step: .board, isSuccess: false),
                ["action": "redo", "step": "board", "result": "failure"]
            ),
            (
                HouseworkAnalyticsAction.addHelper(step: .detail, isSuccess: true),
                ["action": "add_helper", "step": "detail", "result": "success"]
            ),
            (
                HouseworkAnalyticsAction.addHelper(step: .detail, isSuccess: false),
                ["action": "add_helper", "step": "detail", "result": "failure"]
            ),
            (
                HouseworkAnalyticsAction.sendThanks(step: .thanks, isSuccess: true),
                ["action": "send_thanks", "step": "thanks", "result": "success"]
            ),
            (
                HouseworkAnalyticsAction.sendThanks(step: .board, isSuccess: false),
                ["action": "send_thanks", "step": "board", "result": "failure"]
            ),
            (
                HouseworkAnalyticsAction.sendThanks(step: .commentPrompt, isSuccess: true),
                ["action": "send_thanks", "step": "comment_prompt", "result": "success"]
            ),
            (
                HouseworkAnalyticsAction.sendThanks(step: .appIntent, isSuccess: true),
                ["action": "send_thanks", "step": "app_intent", "result": "success"]
            ),
            (
                HouseworkAnalyticsAction.editThanks(step: .thanks, isSuccess: true),
                ["action": "edit_thanks", "step": "thanks", "result": "success"]
            ),
            (
                HouseworkAnalyticsAction.editThanks(step: .thanks, isSuccess: false),
                ["action": "edit_thanks", "step": "thanks", "result": "failure"]
            ),
            (
                HouseworkAnalyticsAction.editMemo(step: .detail, isSuccess: true),
                ["action": "edit_memo", "step": "detail", "result": "success"]
            ),
            (
                HouseworkAnalyticsAction.editMemo(step: .detail, isSuccess: false),
                ["action": "edit_memo", "step": "detail", "result": "failure"]
            ),
            (
                HouseworkAnalyticsAction.addImage(step: .detail, isSuccess: true),
                ["action": "add_image", "step": "detail", "result": "success"]
            ),
            (
                HouseworkAnalyticsAction.addImage(step: .board, isSuccess: false),
                ["action": "add_image", "step": "board", "result": "failure"]
            ),
            (
                HouseworkAnalyticsAction.removeImage(step: .detail, isSuccess: true),
                ["action": "remove_image", "step": "detail", "result": "success"]
            ),
            (
                HouseworkAnalyticsAction.returnIncomplete(step: .detail, isSuccess: true),
                ["action": "return_incomplete", "step": "detail", "result": "success"]
            ),
            (
                HouseworkAnalyticsAction.returnIncomplete(step: .dashboard, isSuccess: false),
                ["action": "return_incomplete", "step": "dashboard", "result": "failure"]
            ),
            (
                HouseworkAnalyticsAction.delete(step: .detail, isSuccess: true),
                ["action": "delete", "step": "detail", "result": "success"]
            ),
            (
                HouseworkAnalyticsAction.delete(step: .board, isSuccess: false),
                ["action": "delete", "step": "board", "result": "failure"]
            ),
            (
                HouseworkAnalyticsAction.postpone(step: .board, outcome: .moved, isSuccess: true),
                ["action": "postpone", "step": "board", "kind": "moved", "result": "success"]
            ),
            (
                HouseworkAnalyticsAction.postpone(step: .detail, outcome: .merged, isSuccess: false),
                ["action": "postpone", "step": "detail", "kind": "merged", "result": "failure"]
            ),
        ]
    )
    func housework(action: HouseworkAnalyticsAction, expectedParameters: [String: String]) {
        let actual = AnalyticsEvent.housework(action)

        #expect(actual == AnalyticsEvent(name: "housework", parameters: expectedParameters))
    }

    @Test(
        "家事のお願いの行動を、housework_requestイベントに変換する",
        arguments: [
            (
                HouseworkRequestAnalyticsAction(kind: .request, step: .register, role: .requester, isSuccess: true),
                [
                    "action": "request",
                    "step": "register",
                    "role": "requester",
                    "has_message": "false",
                    "result": "success",
                ]
            ),
            (
                HouseworkRequestAnalyticsAction(kind: .reassign, step: .detail, role: .other, isSuccess: false),
                [
                    "action": "reassign",
                    "step": "detail",
                    "role": "other",
                    "has_message": "false",
                    "result": "failure",
                ]
            ),
            (
                HouseworkRequestAnalyticsAction(kind: .withdraw, step: .board, role: .requestee, isSuccess: true),
                ["action": "withdraw", "step": "board", "role": "requestee", "result": "success"]
            ),
        ]
    )
    func houseworkRequest(action: HouseworkRequestAnalyticsAction, expectedParameters: [String: String]) {
        let actual = AnalyticsEvent.houseworkRequest(action)

        #expect(actual == AnalyticsEvent(name: "housework_request", parameters: expectedParameters))
    }

    @Test("一括操作の件数を渡すと、item_countを数値パラメータとして持つhouseworkイベントに変換する")
    func housework_withItemCount() {
        // Arrange

        let expected = AnalyticsEvent(
            name: "housework",
            parameters: ["action": "send_thanks", "step": "board", "result": "success"],
            numericParameters: ["item_count": 3]
        )

        // Act

        let actual = AnalyticsEvent.housework(.sendThanks(step: .board, isSuccess: true), itemCount: 3)

        // Assert

        #expect(actual == expected)
    }

    @Test(
        "家事テンプレートに関する行動を、action/result（追加・編集時はstep/recurrenceも）のパラメータを持つhousework_templateイベントに変換する",
        arguments: [
            (
                HouseworkTemplateAnalyticsAction.apply(isSuccess: true),
                ["action": "apply", "result": "success"]
            ),
            (
                HouseworkTemplateAnalyticsAction.apply(isSuccess: false),
                ["action": "apply", "result": "failure"]
            ),
            (
                HouseworkTemplateAnalyticsAction.create(
                    isSuccess: true,
                    step: .template,
                    recurrence: .weekly([.monday])
                ),
                ["action": "create", "result": "success", "step": "template", "recurrence": "weekly"]
            ),
            (
                HouseworkTemplateAnalyticsAction.create(
                    isSuccess: false,
                    step: .register,
                    recurrence: .monthly(.dayOfMonth(25))
                ),
                ["action": "create", "result": "failure", "step": "register", "recurrence": "monthly"]
            ),
            (
                HouseworkTemplateAnalyticsAction.edit(
                    isSuccess: true,
                    recurrence: .weekly([.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday])
                ),
                ["action": "edit", "result": "success", "recurrence": "daily"]
            ),
            (
                HouseworkTemplateAnalyticsAction.edit(isSuccess: false, recurrence: .weekly([.friday])),
                ["action": "edit", "result": "failure", "recurrence": "weekly"]
            ),
            (
                HouseworkTemplateAnalyticsAction.delete(isSuccess: true),
                ["action": "delete", "result": "success"]
            ),
            (
                HouseworkTemplateAnalyticsAction.delete(isSuccess: false),
                ["action": "delete", "result": "failure"]
            ),
        ]
    )
    func houseworkTemplate(action: HouseworkTemplateAnalyticsAction, expectedParameters: [String: String]) {
        let actual = AnalyticsEvent.houseworkTemplate(action)

        #expect(actual == AnalyticsEvent(name: "housework_template", parameters: expectedParameters))
    }

    @Test(
        "いつもの家事に関する行動を、action/step/resultのパラメータを持つfrequent_houseworkイベントに変換する",
        arguments: [
            (
                FrequentHouseworkAnalyticsAction.create(step: .management, isSuccess: true),
                ["action": "create", "step": "management", "result": "success"]
            ),
            (
                FrequentHouseworkAnalyticsAction.create(step: .register, isSuccess: false),
                ["action": "create", "step": "register", "result": "failure"]
            ),
            (
                FrequentHouseworkAnalyticsAction.create(step: .template, isSuccess: true),
                ["action": "create", "step": "template", "result": "success"]
            ),
            (
                FrequentHouseworkAnalyticsAction.edit(isSuccess: true),
                ["action": "edit", "result": "success"]
            ),
            (
                FrequentHouseworkAnalyticsAction.delete(isSuccess: false),
                ["action": "delete", "result": "failure"]
            ),
            (
                FrequentHouseworkAnalyticsAction.importFromTemplate(isSuccess: true),
                ["action": "import", "result": "success"]
            ),
            (
                FrequentHouseworkAnalyticsAction.limitReached(step: .register),
                ["action": "limit_reached", "step": "register"]
            ),
            (
                FrequentHouseworkAnalyticsAction.createCategory(isSuccess: true),
                ["action": "create_category", "result": "success"]
            ),
            (
                FrequentHouseworkAnalyticsAction.editCategory(isSuccess: false),
                ["action": "edit_category", "result": "failure"]
            ),
            (
                FrequentHouseworkAnalyticsAction.deleteCategory(isSuccess: true),
                ["action": "delete_category", "result": "success"]
            ),
        ]
    )
    func frequentHousework(action: FrequentHouseworkAnalyticsAction, expectedParameters: [String: String]) {
        let actual = AnalyticsEvent.frequentHousework(action)

        #expect(actual == AnalyticsEvent(name: "frequent_housework", parameters: expectedParameters))
    }

    @Test(
        "同居人グループ作成フローの進捗を、method/action/resultのパラメータを持つcohabitant_registrationイベントに変換する",
        arguments: [
            (
                CohabitantRegistrationAnalyticsAction.started(method: .p2p),
                ["method": "p2p", "action": "started"]
            ),
            (
                CohabitantRegistrationAnalyticsAction.started(method: .link),
                ["method": "link", "action": "started"]
            ),
            (
                CohabitantRegistrationAnalyticsAction.peerFound,
                ["method": "p2p", "action": "peer_found"]
            ),
            (
                CohabitantRegistrationAnalyticsAction.completed(method: .p2p, isSuccess: true),
                ["method": "p2p", "action": "completed", "result": "success"]
            ),
            (
                CohabitantRegistrationAnalyticsAction.completed(method: .p2p, isSuccess: false),
                ["method": "p2p", "action": "completed", "result": "failure"]
            ),
            (
                CohabitantRegistrationAnalyticsAction.completed(method: .link, isSuccess: true),
                ["method": "link", "action": "completed", "result": "success"]
            ),
            (
                CohabitantRegistrationAnalyticsAction.completed(method: .link, isSuccess: false),
                ["method": "link", "action": "completed", "result": "failure"]
            ),
        ]
    )
    func cohabitantRegistration(
        action: CohabitantRegistrationAnalyticsAction,
        expectedParameters: [String: String]
    ) {
        let actual = AnalyticsEvent.cohabitantRegistration(action)

        #expect(actual == AnalyticsEvent(name: "cohabitant_registration", parameters: expectedParameters))
    }

    @Test(
        "プッシュ通知の権限リクエストに関する行動を、step/action/resultのパラメータを持つnotification_permissionイベントに変換する",
        arguments: [
            (
                NotificationPermissionAnalyticsAction.permissionRequested(step: .onboarding, isGranted: true),
                ["step": "onboarding", "action": "permission_requested", "result": "granted"]
            ),
            (
                NotificationPermissionAnalyticsAction.permissionRequested(step: .onboarding, isGranted: false),
                ["step": "onboarding", "action": "permission_requested", "result": "denied"]
            ),
            (
                NotificationPermissionAnalyticsAction.permissionRequested(step: .setting, isGranted: true),
                ["step": "setting", "action": "permission_requested", "result": "granted"]
            ),
            (
                NotificationPermissionAnalyticsAction.permissionRequested(step: .setting, isGranted: false),
                ["step": "setting", "action": "permission_requested", "result": "denied"]
            ),
            (
                NotificationPermissionAnalyticsAction.permissionRequested(step: .setting, isGranted: nil),
                ["step": "setting", "action": "permission_requested"]
            ),
            (
                NotificationPermissionAnalyticsAction.skipped(step: .onboarding),
                ["step": "onboarding", "action": "skipped"]
            ),
            (
                NotificationPermissionAnalyticsAction.skipped(step: .setting),
                ["step": "setting", "action": "skipped"]
            ),
        ]
    )
    func notificationPermission(
        action: NotificationPermissionAnalyticsAction,
        expectedParameters: [String: String]
    ) {
        let actual = AnalyticsEvent.notificationPermission(action)

        #expect(actual == AnalyticsEvent(name: "notification_permission", parameters: expectedParameters))
    }

    @Test(
        "広告に関する行動を、action/stepのパラメータを持つadvertisementイベントに変換する",
        arguments: [
            (
                AdvertisementAnalyticsStep.dashboard,
                ["action": "remove_ads_link_tapped", "step": "dashboard"]
            ),
            (
                AdvertisementAnalyticsStep.contributionAnalytics,
                ["action": "remove_ads_link_tapped", "step": "contribution_analytics"]
            ),
            (
                AdvertisementAnalyticsStep.template,
                ["action": "remove_ads_link_tapped", "step": "template"]
            ),
        ]
    )
    func advertisement(step: AdvertisementAnalyticsStep, expectedParameters: [String: String]) {
        let actual = AnalyticsEvent.advertisement(step: step)

        #expect(actual == AnalyticsEvent(name: "advertisement", parameters: expectedParameters))
    }

    @Test(
        "アプリの評価のリクエストを、triggerのパラメータを持つapp_reviewイベントに変換する",
        arguments: [
            (AppReviewTrigger.purchase, ["trigger": "purchase"]),
            (AppReviewTrigger.thanksCount, ["trigger": "thanks_count"]),
            (AppReviewTrigger.thanksAfterTwoWeeks, ["trigger": "thanks_after_two_weeks"]),
        ]
    )
    func appReview(trigger: AppReviewTrigger, expectedParameters: [String: String]) {
        let actual = AnalyticsEvent.appReview(trigger: trigger)

        #expect(actual == AnalyticsEvent(name: "app_review", parameters: expectedParameters))
    }

    @Test(
        "契約中プランの管理に関する行動を、action/resultのパラメータを持つsubscriptionイベントに変換する",
        arguments: [
            (
                SubscriptionAnalyticsAction.restore(isSuccess: true),
                ["action": "restore", "result": "success"]
            ),
            (
                SubscriptionAnalyticsAction.restore(isSuccess: false),
                ["action": "restore", "result": "failure"]
            ),
            (
                SubscriptionAnalyticsAction.manageOpened(isSuccess: true),
                ["action": "manage_opened", "result": "success"]
            ),
            (
                SubscriptionAnalyticsAction.manageOpened(isSuccess: false),
                ["action": "manage_opened", "result": "failure"]
            ),
        ]
    )
    func subscription(action: SubscriptionAnalyticsAction, expectedParameters: [String: String]) {
        let actual = AnalyticsEvent.subscription(action)

        #expect(actual == AnalyticsEvent(name: "subscription", parameters: expectedParameters))
    }

    @Test(
        "Paywallの表示・クローズを、step/action/resultのパラメータを持つpaywallイベントに変換する",
        arguments: [
            (
                PaywallAnalyticsAction.shown(step: .onboarding),
                ["step": "onboarding", "action": "shown"]
            ),
            (
                PaywallAnalyticsAction.shown(step: .dashboardAd),
                ["step": "dashboard_ad", "action": "shown"]
            ),
            (
                PaywallAnalyticsAction.shown(step: .boardAd),
                ["step": "board_ad", "action": "shown"]
            ),
            (
                PaywallAnalyticsAction.shown(step: .boardStorageLimit),
                ["step": "board_storage_limit", "action": "shown"]
            ),
            (
                PaywallAnalyticsAction.shown(step: .boardDatePicker),
                ["step": "board_date_picker", "action": "shown"]
            ),
            (
                PaywallAnalyticsAction.shown(step: .templateAd),
                ["step": "template_ad", "action": "shown"]
            ),
            (
                PaywallAnalyticsAction.shown(step: .contributionStorageLimit),
                ["step": "contribution_storage_limit", "action": "shown"]
            ),
            (
                PaywallAnalyticsAction.shown(step: .setting),
                ["step": "setting", "action": "shown"]
            ),
            (
                PaywallAnalyticsAction.shown(step: .subscriptionManagement),
                ["step": "subscription_management", "action": "shown"]
            ),
            (
                PaywallAnalyticsAction.shown(step: .frequentHouseworkLimit),
                ["step": "frequent_housework_limit", "action": "shown"]
            ),
            (
                PaywallAnalyticsAction.closed(step: .onboarding, isPremium: true),
                ["step": "onboarding", "action": "closed", "result": "purchased"]
            ),
            (
                PaywallAnalyticsAction.closed(step: .onboarding, isPremium: false),
                ["step": "onboarding", "action": "closed", "result": "not_purchased"]
            ),
        ]
    )
    func paywall(action: PaywallAnalyticsAction, expectedParameters: [String: String]) {
        let actual = AnalyticsEvent.paywall(action)

        #expect(actual == AnalyticsEvent(name: "paywall", parameters: expectedParameters))
    }

    @Test(
        "ねぎらいのコメントの表示・タップ・閉じる・評価を、action/kind/step（評価はresultも）のパラメータを持つencouragement_commentイベントに変換する",
        arguments: [
            (
                EncouragementCommentAnalyticsAction.shown(kind: .selfPraise, step: .dashboard),
                ["action": "shown", "kind": "self_praise", "step": "dashboard"]
            ),
            (
                EncouragementCommentAnalyticsAction.shown(kind: .neutral, step: .dashboard),
                ["action": "shown", "kind": "neutral", "step": "dashboard"]
            ),
            (
                EncouragementCommentAnalyticsAction.shown(kind: .thanksPrompt, step: .dashboard),
                ["action": "shown", "kind": "thanks_prompt", "step": "dashboard"]
            ),
            (
                EncouragementCommentAnalyticsAction.shown(kind: .receivedThanks, step: .dashboard),
                ["action": "shown", "kind": "received_thanks", "step": "dashboard"]
            ),
            (
                EncouragementCommentAnalyticsAction.tapped(kind: .thanksPrompt, step: .dashboard),
                ["action": "tapped", "kind": "thanks_prompt", "step": "dashboard"]
            ),
            (
                EncouragementCommentAnalyticsAction.dismissed(kind: .receivedThanks, step: .dashboard),
                ["action": "dismissed", "kind": "received_thanks", "step": "dashboard"]
            ),
            (
                EncouragementCommentAnalyticsAction.rated(kind: .selfPraise, rating: .good, step: .dashboard),
                ["action": "rated", "kind": "self_praise", "result": "good", "step": "dashboard"]
            ),
            (
                EncouragementCommentAnalyticsAction.rated(kind: .selfPraise, rating: .bad, step: .dashboard),
                ["action": "rated", "kind": "self_praise", "result": "bad", "step": "dashboard"]
            ),
        ]
    )
    func encouragementComment(action: EncouragementCommentAnalyticsAction, expectedParameters: [String: String]) {
        let actual = AnalyticsEvent.encouragementComment(action)

        #expect(actual == AnalyticsEvent(name: "encouragement_comment", parameters: expectedParameters))
    }

    @Test(
        "グループ登録直後のチュートリアルに関する行動を、action/stepのパラメータを持つregistration_tutorialイベントに変換する",
        arguments: [
            (
                RegistrationTutorialAnalyticsAction.completed,
                ["action": "completed"]
            ),
            (
                RegistrationTutorialAnalyticsAction.skipped(step: .dashboard),
                ["action": "skipped", "step": "dashboard"]
            ),
            (
                RegistrationTutorialAnalyticsAction.skipped(step: .housework),
                ["action": "skipped", "step": "housework"]
            ),
            (
                RegistrationTutorialAnalyticsAction.skipped(step: .thanks),
                ["action": "skipped", "step": "thanks"]
            ),
            (
                RegistrationTutorialAnalyticsAction.skipped(step: .houseworkTemplate),
                ["action": "skipped", "step": "housework_template"]
            ),
        ]
    )
    func registrationTutorial(
        action: RegistrationTutorialAnalyticsAction,
        expectedParameters: [String: String]
    ) {
        let actual = AnalyticsEvent.registrationTutorial(action)

        #expect(actual == AnalyticsEvent(name: "registration_tutorial", parameters: expectedParameters))
    }

    @Test(
        "画面を初めて開いたときのチュートリアルに関する行動を、screen/action/stepのパラメータを持つscreen_tutorialイベントに変換する",
        arguments: [
            (
                ScreenTutorialAnalyticsAction.completed(screen: .registerHousework),
                ["screen": "register_housework", "action": "completed"]
            ),
            (
                ScreenTutorialAnalyticsAction.completed(screen: .houseworkTemplate),
                ["screen": "housework_template", "action": "completed"]
            ),
            (
                ScreenTutorialAnalyticsAction.skipped(screen: .registerHousework, step: "input_source"),
                ["screen": "register_housework", "action": "skipped", "step": "input_source"]
            ),
            (
                ScreenTutorialAnalyticsAction.skipped(screen: .houseworkTemplate, step: "add_item"),
                ["screen": "housework_template", "action": "skipped", "step": "add_item"]
            ),
        ]
    )
    func screenTutorial(
        action: ScreenTutorialAnalyticsAction,
        expectedParameters: [String: String]
    ) {
        let actual = AnalyticsEvent.screenTutorial(action)

        #expect(actual == AnalyticsEvent(name: "screen_tutorial", parameters: expectedParameters))
    }

    @Test(
        "ありがとうを促すLive Activityに関する行動を、actionのパラメータを持つthanks_live_activityイベントに変換する",
        arguments: [
            (ThanksLiveActivityAnalyticsAction.opened, ["action": "open"]),
            (
                ThanksLiveActivityAnalyticsAction.settingChanged(isEnabled: true),
                ["action": "setting_change", "is_enabled": "true"]
            ),
            (
                ThanksLiveActivityAnalyticsAction.settingChanged(isEnabled: false),
                ["action": "setting_change", "is_enabled": "false"]
            ),
        ]
    )
    func thanksLiveActivity(
        action: ThanksLiveActivityAnalyticsAction,
        expectedParameters: [String: String]
    ) {
        let actual = AnalyticsEvent.thanksLiveActivity(action)

        #expect(actual == AnalyticsEvent(name: "thanks_live_activity", parameters: expectedParameters))
    }

    @Test(
        "App Intentの実行を、action/resultのパラメータを持つapp_intentイベントに変換する",
        arguments: [
            (
                AppIntentAnalyticsIntent.completeHousework,
                AppIntentAnalyticsResult.success,
                "complete_housework",
                "success"
            ),
            (.openHouseworkComplete, .success, "open_housework_complete", "success"),
            (.sendThanks, .notFound, "send_thanks", "not_found"),
            (.showContributionSummary, .notLoggedIn, "show_contribution_summary", "not_logged_in"),
            (.openContributionAnalytics, .success, "open_contribution_analytics", "success"),
            (.completeHousework, .alreadyCompleted, "complete_housework", "already_completed"),
            (.completeHousework, .noCohabitant, "complete_housework", "no_cohabitant"),
            (.completeHousework, .updateRequired, "complete_housework", "update_required"),
            (.completeHousework, .underMaintenance, "complete_housework", "under_maintenance"),
            (.completeHousework, .failure, "complete_housework", "failure"),
            (.sendThanks, .pendingSync, "send_thanks", "pending_sync"),
            (.recordHousework, .success, "record_housework", "success"),
            (.recordHousework, .cancelled, "record_housework", "cancelled"),
            (.registerHousework, .alreadyRegistered, "register_housework", "already_registered"),
            (.registerHousework, .memoLimitExceeded, "register_housework", "memo_limit_exceeded"),
        ]
    )
    func appIntent(
        intent: AppIntentAnalyticsIntent,
        result: AppIntentAnalyticsResult,
        expectedIntent: String,
        expectedResult: String
    ) {
        let actual = AnalyticsEvent.appIntent(intent, result: result)

        #expect(actual == AnalyticsEvent(
            name: "app_intent",
            parameters: ["action": expectedIntent, "result": expectedResult]
        ))
    }

}
