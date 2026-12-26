//
//  OnboardingViewModelFixture.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain

/// 招待の有効期限。テストの中では比べるだけなので固定にする
let onboardingInvitationExpiresAt = Date(timeIntervalSince1970: 1_800_000_000)

/// 発行する招待
let onboardingIssuedInvitation = CohabitantInvitation(
    token: "issuedToken",
    cohabitantId: nil,
    expiresAt: onboardingInvitationExpiresAt
)

/// クリップボードに入っている、読める招待リンク
let onboardingPasteboardInvitationURL = URL(string: "https://homete-ios-dev-e3ef7.web.app/invite/pastedToken")

/// オンボーディングのテストで使う、外部との境界（Client）を差し替えた依存
///
/// 認証は`AuthViewModelFixture`を使い、Analyticsのイベントもそこに記録する
@MainActor
struct OnboardingViewModelFixture {

    struct Setup {

        /// 通知の権限が決定済みか
        var isNotificationDetermined = false
        /// 通知の権限のリクエストで許可されるか
        var isNotificationGranted = true
        /// アカウントの登録に失敗させるときのエラー
        var registerError: (any Error)?
        /// 招待の発行に失敗させるときのエラー
        var issueError: (any Error)?
        /// クリップボードの内容
        var pasteboardURL: URL?
        /// ログイン中のアカウント。ニックネームを登録した後から始めるときに入れる
        var account: Account?

    }

    let auth: AuthViewModelFixture
    let accountStore: AccountStore
    let pendingInvitationStore = PendingInvitationStore()
    let sentInvitationStore: SentInvitationStore
    /// 通知の権限・案内の記録に届いた操作
    let notificationCalls: TestBox<[NotificationCall]>
    /// 端末に保存した、送った招待
    let savedInvitations: TestBox<[SentCohabitantInvitation]>
    let dependencies: OnboardingDependencies

    var tasks: TaskTracker {
        auth.tasks
    }

    var events: [AnalyticsEvent] {
        auth.events.value
    }

    init(_ setup: Setup) {
        let auth = AuthViewModelFixture(failing: [:])
        let notificationCalls = TestBox(value: [NotificationCall]())
        let savedInvitations = TestBox(value: [SentCohabitantInvitation]())
        let accountStore = AccountStore(
            accountInfoClient: .init(insertOrUpdate: { _ in
                if let error = setup.registerError {
                    throw error
                }
            }),
            account: setup.account
        )
        let sentInvitationStore = SentInvitationStore(
            sentInvitationClient: .init(save: { savedInvitations.value.append($0) })
        )
        dependencies = OnboardingDependencies(
            authSubscriptionSyncUseCase: AuthSubscriptionSyncUseCase(
                accountStore: accountStore,
                cohabitantStore: CohabitantStore(),
                subscriptionStore: SubscriptionStore(),
                houseworkManager: .init(houseworkClient: .previewValue),
                analyticsClient: auth.analyticsClient,
                sentInvitationStore: sentInvitationStore
            ),
            notificationPermissionUseCase: Self.makeNotificationPermissionUseCase(setup, calls: notificationCalls),
            analyticsClient: auth.analyticsClient,
            cohabitantInvitationClient: Self.makeCohabitantInvitationClient(setup),
            pasteboardClient: .init(
                detectProbableWebURL: { .init(hasProbableWebURL: setup.pasteboardURL != nil, changeCount: 1) },
                readURL: { .init(url: setup.pasteboardURL, changeCount: 1) }
            ),
            isInvitationAvailable: true,
            accountStore: accountStore,
            accountAuthStore: auth.accountAuthStore,
            pendingInvitationStore: pendingInvitationStore,
            sentInvitationStore: sentInvitationStore
        )
        self.auth = auth
        self.accountStore = accountStore
        self.sentInvitationStore = sentInvitationStore
        self.notificationCalls = notificationCalls
        self.savedInvitations = savedInvitations
    }

}

private extension OnboardingViewModelFixture {

    static func makeNotificationPermissionUseCase(
        _ setup: Setup,
        calls: TestBox<[NotificationCall]>
    ) -> NotificationPermissionUseCase {
        NotificationPermissionUseCase(
            notificationPermissionClient: .init(
                requestAuthorization: {
                    calls.value.append(.requestAuthorization)
                    return setup.isNotificationGranted
                },
                registerForRemoteNotifications: { calls.value.append(.registerForRemoteNotifications) },
                isAuthorizationDetermined: { setup.isNotificationDetermined },
                isAuthorized: { setup.isNotificationGranted }
            ),
            notificationGuideStateClient: .init(
                loadHasGuidedOnOnboarding: { false },
                saveHasGuidedOnOnboarding: { calls.value.append(.saveHasGuided($0)) }
            )
        )
    }

    static func makeCohabitantInvitationClient(_ setup: Setup) -> CohabitantInvitationClient {
        CohabitantInvitationClient(
            issue: {
                if let error = setup.issueError {
                    throw error
                }
                return onboardingIssuedInvitation
            },
            fetch: { _ in .preview },
            join: { _ in .init(cohabitantId: "joinedCohabitantId", isNewMember: true) }
        )
    }

}

/// 通知の権限・案内の記録に届いた操作
enum NotificationCall: Equatable {

    case requestAuthorization
    case registerForRemoteNotifications
    case saveHasGuided(Bool)

}
