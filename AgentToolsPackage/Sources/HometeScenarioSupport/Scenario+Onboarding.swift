//
//  Scenario+Onboarding.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

/// オンボーディングのシナリオで決めること
public struct OnboardingSetup: Sendable {

    /// 匿名で始めたか。Apple IDでログインして始めたなら`false`（Apple連携のステップが出ない）
    public var isAnonymous: Bool
    /// 通知の権限が決定済みか。決定済みなら通知の案内のステップが出ない
    public var isNotificationDetermined: Bool
    /// 招待の発行を失敗させるか
    public var failsInvitation: Bool
    /// クリップボードに招待リンクが入っているか
    public var hasPasteboardInvitation: Bool

    public init(
        isAnonymous: Bool = true,
        isNotificationDetermined: Bool = false,
        failsInvitation: Bool = false,
        hasPasteboardInvitation: Bool = true
    ) {
        self.isAnonymous = isAnonymous
        self.isNotificationDetermined = isNotificationDetermined
        self.failsInvitation = failsInvitation
        self.hasPasteboardInvitation = hasPasteboardInvitation
    }

}

public extension Scenario {

    static let onboarding = Scenario(
        name: "onboarding",
        summary: "匿名で始めた（`anonymous`）オンボーディング。ニックネームの登録から始まり、通知の権限は未決定で、"
            + "クリップボードに招待リンクがある。パートナー登録で行動すると、Apple連携を求める",
        root: .auth(.onboarding(.init()))
    )

    static let onboardingApple = Scenario(
        name: "onboarding-apple",
        summary: "Apple IDでログインして始めた（`own`）オンボーディング。通知の権限は決定済みで、"
            + "Apple連携と通知の案内のステップが出ない",
        root: .auth(.onboarding(.init(isAnonymous: false, isNotificationDetermined: true)))
    )

    static let onboardingFails = Scenario(
        name: "onboarding-fails",
        summary: "`onboarding` と同じ。招待の発行に失敗し、クリップボードに招待リンクが無い",
        root: .auth(.onboarding(.init(failsInvitation: true, hasPasteboardInvitation: false)))
    )

}

extension Scenario {

    /// 発行する招待のトークン
    static let issuedInvitationToken = "fixture-issued-token"
    /// クリップボードの招待リンクのトークン
    static let pastedInvitationToken = "fixture-pasted-token"

    /// - Note: iOSでは表示した直後の`.task`で`.appeared`を送り、通知の案内が要るかを確かめる
    @MainActor
    func makeOnboardingRoot(
        _ setup: OnboardingSetup,
        tasks: TaskTracker,
        lifetime: ScenarioLifetime
    ) -> AgentSession.AuthRoot {
        let authInfo = AccountAuthResult(
            id: setup.isAnonymous ? FixtureAuthBackend.anonymousAccountId : FixtureAuthBackend.appleAccountId,
            isAnonymous: setup.isAnonymous
        )
        let accountAuthStore = makeAccountAuthStore(.init(currentAuth: authInfo), lifetime: lifetime)
        let session = OnboardingSession(
            authInfo: authInfo,
            dependencies: makeOnboardingDependencies(setup, accountAuthStore: accountAuthStore),
            tasks: tasks
        )
        session.flow.send(.appeared)
        return .onboarding(session)
    }

}

extension Scenario {

    /// - Note: アカウントの購読は、fixtureではすぐ終わる（`AccountInfoClient`の既定）。アプリの一番下のシナリオでも使う
    @MainActor
    func makeOnboardingDependencies(
        _ setup: OnboardingSetup,
        accountAuthStore: AccountAuthStore
    ) -> OnboardingDependencies {
        let accountStore = AccountStore()
        let sentInvitationStore = SentInvitationStore()
        return makeOnboardingDependencies(
            setup,
            stores: .init(
                accountAuthStore: accountAuthStore,
                accountStore: accountStore,
                sentInvitationStore: sentInvitationStore,
                pendingInvitationStore: PendingInvitationStore(),
                authSubscriptionSyncUseCase: AuthSubscriptionSyncUseCase(
                    accountStore: accountStore,
                    cohabitantStore: CohabitantStore(),
                    subscriptionStore: SubscriptionStore(),
                    houseworkManager: HouseworkManager(houseworkClient: .previewValue),
                    sentInvitationStore: sentInvitationStore
                )
            )
        )
    }

    /// - Parameter stores: iOSでアプリの一番下と共有しているStore。アプリの一番下のシナリオは、自分のものを渡す
    @MainActor
    func makeOnboardingDependencies(
        _ setup: OnboardingSetup,
        stores: OnboardingSharedStores
    ) -> OnboardingDependencies {
        let pastedURL = setup.hasPasteboardInvitation
            ? CohabitantInvitationLink.url(token: Self.pastedInvitationToken)
            : nil
        return OnboardingDependencies(
            authSubscriptionSyncUseCase: stores.authSubscriptionSyncUseCase,
            notificationPermissionUseCase: NotificationPermissionUseCase(
                notificationPermissionClient: .init(
                    requestAuthorization: { true },
                    registerForRemoteNotifications: {},
                    isAuthorizationDetermined: { [isDetermined = setup.isNotificationDetermined] in isDetermined },
                    isAuthorized: { true }
                ),
                notificationGuideStateClient: .init(
                    loadHasGuidedOnOnboarding: { false },
                    saveHasGuidedOnOnboarding: { _ in }
                )
            ),
            analyticsClient: .previewValue,
            cohabitantInvitationClient: .init(
                issue: { [fails = setup.failsInvitation, expiresAt = Self.now.addingTimeInterval(24 * 60 * 60)] in
                    if fails {
                        throw DomainError.noNetwork
                    }
                    return .init(token: Self.issuedInvitationToken, cohabitantId: nil, expiresAt: expiresAt)
                },
                fetch: { _ in .preview },
                join: { _ in .init(cohabitantId: AppIntrospector.joinedCohabitantId, isNewMember: true) }
            ),
            pasteboardClient: .init(
                detectProbableWebURL: { .init(hasProbableWebURL: pastedURL != nil, changeCount: 1) },
                readURL: { .init(url: pastedURL, changeCount: 1) }
            ),
            isInvitationAvailable: true,
            accountStore: stores.accountStore,
            accountAuthStore: stores.accountAuthStore,
            pendingInvitationStore: stores.pendingInvitationStore,
            sentInvitationStore: stores.sentInvitationStore
        )
    }

}

/// iOSで、オンボーディングとアプリの一番下（RootView）が共有しているStore
@MainActor
struct OnboardingSharedStores {

    let accountAuthStore: AccountAuthStore
    let accountStore: AccountStore
    let sentInvitationStore: SentInvitationStore
    /// 招待リンクから開いたときに保持するトークン。iOSでは説明画面とも共有している
    let pendingInvitationStore: PendingInvitationStore
    let authSubscriptionSyncUseCase: AuthSubscriptionSyncUseCase

}
