//
//  OnboardingDependencies.swift
//  LocalPackage
//

import HometeDomain

/// オンボーディングの各ステップが使う外部依存とStore
///
/// ステップごとの画面のViewModelはオンボーディングの流れ（`OnboardingFlowViewModel`）が作るので、まとめて渡す
@MainActor
public struct OnboardingDependencies {

    public let authSubscriptionSyncUseCase: AuthSubscriptionSyncUseCase
    public let notificationPermissionUseCase: NotificationPermissionUseCase
    public let analyticsClient: AnalyticsClient
    public let cohabitantInvitationClient: CohabitantInvitationClient
    public let pasteboardClient: PasteboardClient
    /// この端末から招待リンクを作れるか
    public let isInvitationAvailable: Bool
    /// ログイン中のアカウント。パートナー登録で参加・P2P登録をするとグループIDが入る
    public let accountStore: AccountStore
    /// 認証の状態。Apple連携をすると匿名でなくなる
    public let accountAuthStore: AccountAuthStore
    public let pendingInvitationStore: PendingInvitationStore
    public let sentInvitationStore: SentInvitationStore

    public init(
        authSubscriptionSyncUseCase: AuthSubscriptionSyncUseCase,
        notificationPermissionUseCase: NotificationPermissionUseCase,
        analyticsClient: AnalyticsClient,
        cohabitantInvitationClient: CohabitantInvitationClient,
        pasteboardClient: PasteboardClient,
        isInvitationAvailable: Bool,
        accountStore: AccountStore,
        accountAuthStore: AccountAuthStore,
        pendingInvitationStore: PendingInvitationStore,
        sentInvitationStore: SentInvitationStore
    ) {
        self.authSubscriptionSyncUseCase = authSubscriptionSyncUseCase
        self.notificationPermissionUseCase = notificationPermissionUseCase
        self.analyticsClient = analyticsClient
        self.cohabitantInvitationClient = cohabitantInvitationClient
        self.pasteboardClient = pasteboardClient
        self.isInvitationAvailable = isInvitationAvailable
        self.accountStore = accountStore
        self.accountAuthStore = accountAuthStore
        self.pendingInvitationStore = pendingInvitationStore
        self.sentInvitationStore = sentInvitationStore
    }

}
