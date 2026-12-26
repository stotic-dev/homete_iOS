//
//  AppLaunchSnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// アプリの一番下（RootView）が出している画面
public struct AppLaunchSnapshot: Codable, Equatable, Sendable {

    /// 出している画面（`maintenance`・`forceUpdate`・`launching`・`welcome`・`onboarding`・`home`・`accountLink`）
    public var screen: String
    /// ホーム・Apple連携の画面で使うアカウントのID。オンボーディングでは、サインインしたユーザーのID
    public var accountId: String?
    /// 匿名で使っているか。説明画面・起動中などでは`nil`
    public var isAnonymous: Bool?
    /// 参加しているグループのID。ホーム・Apple連携の画面でだけ出す
    public var cohabitantId: String?
    /// サインイン後にアカウントを取得できず、説明画面へ戻したときのエラー
    public var accountLoadFailure: String?

    public init(
        screen: String,
        accountId: String? = nil,
        isAnonymous: Bool? = nil,
        cohabitantId: String? = nil,
        accountLoadFailure: String? = nil
    ) {
        self.screen = screen
        self.accountId = accountId
        self.isAnonymous = isAnonymous
        self.cohabitantId = cohabitantId
        self.accountLoadFailure = accountLoadFailure
    }

}

@MainActor
extension AppLaunchSnapshot {

    init(_ launch: AppLaunchViewModel) {
        let failure = launch.accountLoadFailure.map(SnapshotName.error)
        switch launch.screen {
        case .maintenance:
            self.init(screen: "maintenance")

        case .forceUpdate:
            self.init(screen: "forceUpdate")

        case .launching:
            self.init(screen: "launching")

        case .welcome:
            self.init(screen: "welcome", accountLoadFailure: failure)

        case let .onboarding(auth):
            self.init(screen: "onboarding", accountId: auth.id, isAnonymous: auth.isAnonymous)

        case let .home(context):
            self.init(screen: "home", context: context)

        case let .accountLink(context):
            self.init(screen: "accountLink", context: context)
        }
    }

    private init(screen: String, context: LoginContext) {
        self.init(
            screen: screen,
            accountId: context.account.id,
            isAnonymous: context.isAnonymous,
            cohabitantId: context.account.cohabitantId
        )
    }

}
