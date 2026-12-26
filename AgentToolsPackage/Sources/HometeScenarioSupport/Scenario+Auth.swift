//
//  Scenario+Auth.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain
import HometeIntrospection

/// 認証まわりのシナリオで、一番下に出す画面
public enum AuthScenarioRoot: Sendable {

    /// ログイン前の説明画面。サインインしていない状態から始める
    case welcome(WelcomeSetup)
    /// アカウント連携の画面を開く元の画面。連携の画面を出した状態から始める
    case accountLink(AccountLinkSetup)
    /// アカウント登録直後のオンボーディング。ニックネームの登録から始める
    case onboarding(OnboardingSetup)

}

/// ログイン前の説明画面のシナリオで決めること
public struct WelcomeSetup: Sendable {

    public var auth: AuthSetup
    /// 招待リンクを開いてから起動したときの招待した人の名前。招待リンクを開いていなければnil
    public var inviterName: String?

    public init(auth: AuthSetup = .init(), inviterName: String? = nil) {
        self.auth = auth
        self.inviterName = inviterName
    }

}

/// アカウント連携の画面のシナリオで決めること。どれも匿名でサインインしている状態から始める
public struct AccountLinkSetup: Sendable {

    /// 連携を求めた場所。閉じるボタンを出すかが変わる
    public var entry: AccountLinkEntry
    public var link: AuthSetup.LinkOutcome
    /// 既存のアカウントへの切り替えを失敗させるか
    public var failsSwitch: Bool

    public init(entry: AccountLinkEntry, link: AuthSetup.LinkOutcome = .linked, failsSwitch: Bool = false) {
        self.entry = entry
        self.link = link
        self.failsSwitch = failsSwitch
    }

}

public extension Scenario {

    static let welcome = Scenario(
        name: "welcome",
        summary: "ログイン前の説明画面（招待なし）。匿名で始めても、Apple IDでログインしてもサインインできる",
        root: .auth(.welcome(.init()))
    )

    static let welcomeInvited = Scenario(
        name: "welcome-invited",
        summary: "`welcome` と同じ。招待リンクを開いてから起動していて、はなこからの招待を案内する",
        root: .auth(.welcome(.init(inviterName: "はなこ")))
    )

    static let welcomeFails = Scenario(
        name: "welcome-fails",
        summary: "`welcome` と同じ。匿名でのサインインもApple IDでのログインも失敗する",
        root: .auth(.welcome(.init(auth: .init(failsSignIn: true))))
    )

    static let accountLink = Scenario(
        name: "account-link",
        summary: "設定から開いたアカウント連携の画面（閉じられる）。匿名で使っていて、連携できる",
        root: .auth(.accountLink(.init(entry: .setting)))
    )

    static let accountLinkRequired = Scenario(
        name: "account-link-required",
        summary: "匿名のままグループに参加していて、全画面で連携を求められる（閉じられない）",
        root: .auth(.accountLink(.init(entry: .required)))
    )

    static let accountLinkInUse = Scenario(
        name: "account-link-in-use",
        summary: "`account-link` と同じ。Appleアカウントがすでに別のアカウントで使われていて、切り替えるかを確認する",
        root: .auth(.accountLink(.init(entry: .setting, link: .alreadyInUse)))
    )

    static let accountLinkFails = Scenario(
        name: "account-link-fails",
        summary: "`account-link` と同じ。連携に失敗する",
        root: .auth(.accountLink(.init(entry: .setting, link: .fails)))
    )

}

extension Scenario {

    /// 招待リンクのトークン。招待した人の名前は`WelcomeSetup.inviterName`で決める
    static let invitationToken = "fixture-invitation-token"

    @MainActor
    func makeAuthRoot(_ root: AuthScenarioRoot, tasks: TaskTracker, lifetime: ScenarioLifetime) -> AgentSession.Root {
        switch root {
        case let .welcome(setup):
            .auth(makeWelcomeRoot(setup, tasks: tasks, lifetime: lifetime))

        case let .accountLink(setup):
            .auth(makeAccountLinkRoot(setup, tasks: tasks, lifetime: lifetime))

        case let .onboarding(setup):
            .auth(makeOnboardingRoot(setup, tasks: tasks, lifetime: lifetime))
        }
    }

}

private extension Scenario {

    @MainActor
    func makeWelcomeRoot(
        _ setup: WelcomeSetup,
        tasks: TaskTracker,
        lifetime: ScenarioLifetime
    ) -> AgentSession.AuthRoot {
        let store = makeAccountAuthStore(setup.auth, lifetime: lifetime)
        let welcome = WelcomeViewModel(
            accountAuthStore: store,
            cohabitantInvitationClient: .init(fetch: { [inviterName = setup.inviterName] _ in
                .init(inviterName: inviterName, expiresAt: Self.now.addingTimeInterval(24 * 60 * 60))
            }),
            tasks: tasks
        )
        // iOSでは表示した直後の`.task(id:)`で、保持している招待トークンを送る
        welcome.send(.invitationTokenChanged(setup.inviterName == nil ? nil : Self.invitationToken))
        return .welcome(welcome, store)
    }

    @MainActor
    func makeAccountLinkRoot(
        _ setup: AccountLinkSetup,
        tasks: TaskTracker,
        lifetime: ScenarioLifetime
    ) -> AgentSession.AuthRoot {
        let auth = AuthSetup(
            currentAuth: .init(id: FixtureAuthBackend.anonymousAccountId, isAnonymous: true),
            failsSignIn: setup.failsSwitch,
            link: setup.link
        )
        let host = FixtureAccountLinkHost(
            entry: setup.entry,
            accountAuthStore: makeAccountAuthStore(auth, lifetime: lifetime),
            tasks: tasks
        )
        host.openAccountLink()
        return .accountLink(host)
    }

}

/// オンボーディングのシナリオでも使う
extension Scenario {

    /// 認証状態のリスナーは終わらないので、環境を手放すときに止める
    @MainActor
    func makeAccountAuthStore(_ setup: AuthSetup, lifetime: ScenarioLifetime) -> AccountAuthStore {
        makeAccountAuth(setup, lifetime: lifetime).store
    }

    /// 認証のStoreと、その裏のバックエンド。バックエンドのClientを、本番と同じく認証のStore以外にも渡すときに使う
    @MainActor
    func makeAccountAuth(
        _ setup: AuthSetup,
        lifetime: ScenarioLifetime
    ) -> (store: AccountAuthStore, backend: FixtureAuthBackend) {
        let backend = FixtureAuthBackend(setup: setup)
        let store = AccountAuthStore(
            accountAuthClient: backend.client,
            currentAuth: .init(result: setup.currentAuth, alreadyLoadedAtInitiate: true)
        )
        backend.observe(store)
        lifetime.onTearDown {
            backend.finish()
        }
        return (store, backend)
    }

}
