//
//  Scenario+AppLaunch.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let launchSignedOut = Scenario(
        name: "launch-signed-out",
        summary: "サインインしていない状態で起動し、説明画面に入る。匿名で始めるとオンボーディングに、Apple IDでログインすると登録済みの `own` でホームに入る",
        root: .appLaunch(.init())
    )

    static let launchLoggedIn = Scenario(
        name: "launch-logged-in",
        summary: "Apple IDでサインイン済みで、グループに入っているアカウント `own` がある状態で起動し、ホームに入る",
        root: .appLaunch(.init(auth: .init(id: FixtureAuthBackend.appleAccountId)))
    )

    static let launchThanksReceived = Scenario(
        name: "launch-thanks-received",
        summary: "launch-logged-inと同じ。今日の家事が2件とも完了済みで、ダッシュボードの励ましのカードに届いたありがとうが出る（1日3回まで）",
        root: .appLaunch(.init(auth: .init(id: FixtureAuthBackend.appleAccountId))),
        items: thanksReceivedItems
    )

    static let launchNotRegistered = Scenario(
        name: "launch-not-registered",
        summary: "匿名でサインイン済みで、アカウントをまだ登録していない状態で起動し、オンボーディングに入る。全ステップを終えるとホームに入る",
        root: .appLaunch(.init(auth: .init(id: FixtureAuthBackend.anonymousAccountId, isAnonymous: true)))
    )

    static let launchAccountLinkRequired = Scenario(
        name: "launch-account-link-required",
        summary: "匿名のままグループに参加しているアカウント `anonymous` で起動し、全画面のApple連携の画面に入る",
        root: .appLaunch(.init(
            auth: .init(id: FixtureAuthBackend.anonymousAccountId, isAnonymous: true),
            joinsAnonymousAccount: true
        ))
    )

    static let launchAccountLoadFails = Scenario(
        name: "launch-account-load-fails",
        summary: "Apple IDでサインイン済みだが、最初のアカウントの取得だけ失敗する状態で起動する。サインアウトして、失敗を添えた説明画面に戻る。ログインし直すとホームに入る",
        root: .appLaunch(.init(auth: .init(id: FixtureAuthBackend.appleAccountId), accountLoadFailures: 1))
    )

    static let launchNotJoined = Scenario(
        name: "launch-not-joined",
        summary: "グループに入っていない `own` でサインイン済み。未登録のホームに入る。`openJoin` で招待の参加画面を出し、参加するとホームがダッシュボードになる",
        root: .appLaunch(.init(
            auth: .init(id: FixtureAuthBackend.appleAccountId),
            ownAccountHasCohabitant: false
        ))
    )

    static let launchForceUpdate = Scenario(
        name: "launch-force-update",
        summary: "`launch-logged-in` と同じ。強制アップデートが必要で、ホームの代わりに案内を出す",
        root: .appLaunch(.init(auth: .init(id: FixtureAuthBackend.appleAccountId), isForceUpdateRequired: true))
    )

    static let launchMaintenance = Scenario(
        name: "launch-maintenance",
        summary: "`launch-force-update` と同じ。メンテナンス中でもあり、強制アップデートより優先してメンテナンスの案内を出す",
        root: .appLaunch(.init(
            auth: .init(id: FixtureAuthBackend.appleAccountId),
            isForceUpdateRequired: true,
            isUnderMaintenance: true
        ))
    )

}

/// アプリの一番下（RootView）のシナリオで決めること
public struct AppLaunchSetup: Sendable {

    /// 起動したときにサインインしている認証。nilならサインインしていない
    var auth: AccountAuthResult?
    /// 匿名のアカウント（`anonymous`）を、グループに参加した状態で登録しておくか。登録していなければオンボーディングに入る
    var joinsAnonymousAccount = false
    /// 最初から何回のアカウントの取得を失敗させるか
    var accountLoadFailures = 0
    var isForceUpdateRequired = false
    var isUnderMaintenance = false
    /// Apple IDのアカウント`own`がグループに参加しているか。参加していなければ、ホームは未登録の中身になる
    var ownAccountHasCohabitant = true
    /// ホームで招待リンクを開いたときの、招待の概要の取得と参加の結果
    var invitation = CohabitantJoinSetup()

}

extension Scenario {

    /// iOSでは、起動して認証のStoreが最初の認証を読み込むと、RootViewの`onChange`が反映を始める
    @MainActor
    func makeAppLaunchRoot(
        _ setup: AppLaunchSetup,
        _ dependencies: ScenarioRootDependencies
    ) -> AgentSession.Root {
        let tasks = dependencies.tasks
        let lifetime = dependencies.lifetime
        let auth = makeAccountAuth(.init(currentAuth: setup.auth), lifetime: lifetime)
        let host = FixtureAppLaunchHost(
            setup: setup,
            accountAuthStore: auth.store,
            accountAuthClient: auth.backend.signOutTrackingClient(tasks),
            makeOnboarding: { auth, stores, onFinish in
                let session = OnboardingSession(
                    authInfo: auth,
                    dependencies: makeOnboardingDependencies(.init(isAnonymous: auth.isAnonymous), stores: stores),
                    tasks: tasks,
                    onFinish: onFinish
                )
                // iOSでは表示した直後の`.task`で送る
                session.flow.send(.appeared)
                return session
            },
            makeHome: { context, pendingInvitationStore, accountStore in
                makeAppTabHost(
                    context,
                    setup,
                    pendingInvitationStore: pendingInvitationStore,
                    accountStore: accountStore,
                    dependencies
                )
            },
            tasks: tasks
        )
        host.start()
        lifetime.onTearDown {
            host.stop()
        }
        return .appLaunch(host)
    }

}

extension Scenario {

    /// ホームのタブの画面。中身は、ダッシュボード・家事ボードを一番下に出すシナリオと同じ作り方で作る
    ///
    /// 中身はシナリオの家事・グループ（`own`のグループ）を使う。招待リンクから別のグループに参加しても、中身の家事は変わらない
    @MainActor
    func makeAppTabHost(
        _ context: LoginContext,
        _ setup: AppLaunchSetup,
        pendingInvitationStore: PendingInvitationStore,
        accountStore: AccountStore,
        _ dependencies: ScenarioRootDependencies
    ) -> FixtureAppTabHost {
        let backend = FixtureCohabitantInvitationBackend(
            summary: setup.invitation.summary,
            joinResult: setup.invitation.joinResult
        )
        return FixtureAppTabHost(
            context: context,
            pendingInvitationStore: pendingInvitationStore,
            accountStore: accountStore,
            cohabitantInvitationClient: backend.client,
            makeTabRoot: { tab, hasCohabitant in
                guard hasCohabitant else { return .unregisteredHome() }
                return switch tab {
                case .dashboard: makeDashboardRoot(.init(), dependencies)
                case .homework: makeHouseworkBoardRoot(.init(), dependencies)
                }
            },
            tasks: dependencies.tasks
        )
    }

}
