//
//  CohabitantRegistrationDependencies.swift
//  LocalPackage
//

import HometeDomain

/// P2Pでの同居人登録の画面が使う外部依存とStore
@MainActor
public struct CohabitantRegistrationDependencies {

    public let analyticsClient: AnalyticsClient
    public let cohabitantInvitationClient: CohabitantInvitationClient
    public let p2pSessionClient: P2PSessionClient
    /// この端末から招待リンクを作れるか
    public let isInvitationAvailable: Bool
    /// ログイン中のアカウント。入口で取り直し、登録できたらグループIDが入る
    public let accountStore: AccountStore
    /// 招待リンクを共有したら記録する
    public let sentInvitationStore: SentInvitationStore

    public init(
        analyticsClient: AnalyticsClient,
        cohabitantInvitationClient: CohabitantInvitationClient,
        p2pSessionClient: P2PSessionClient,
        isInvitationAvailable: Bool,
        accountStore: AccountStore,
        sentInvitationStore: SentInvitationStore
    ) {
        self.analyticsClient = analyticsClient
        self.cohabitantInvitationClient = cohabitantInvitationClient
        self.p2pSessionClient = p2pSessionClient
        self.isInvitationAvailable = isInvitationAvailable
        self.accountStore = accountStore
        self.sentInvitationStore = sentInvitationStore
    }

}
