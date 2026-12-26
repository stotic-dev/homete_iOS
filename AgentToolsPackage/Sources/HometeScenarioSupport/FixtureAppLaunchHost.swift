//
//  FixtureAppLaunchHost.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain
import HometeIntrospection
import Observation

/// アプリの一番下（RootView）の代役
///
/// iOSのRootViewと同じく、認証・アカウントの変化を見張って`AppLaunchViewModel`へ渡す。
/// 説明画面・オンボーディングは、iOSで画面を差し替えたときと同じく、入るたびに作り、出なくなったら手放す
@MainActor
final class FixtureAppLaunchHost: AppLaunchHosting {

    typealias MakeOnboarding = @MainActor (
        AccountAuthResult,
        AccountAuthStore,
        _ onFinish: @escaping @MainActor (LoginContext) -> Void
    ) -> OnboardingSession

    let launch: AppLaunchViewModel
    private(set) var welcome: WelcomeViewModel?
    let accountAuthStore: AccountAuthStore
    private(set) var onboarding: OnboardingSession?

    private let accountStore: AccountStore
    private let makeOnboarding: MakeOnboarding
    private let tasks: TaskTracker
    private var isStopped = false

    init(
        setup: AppLaunchSetup,
        accountAuthStore: AccountAuthStore,
        makeOnboarding: @escaping MakeOnboarding,
        tasks: TaskTracker
    ) {
        let accountStore = AccountStore(accountInfoClient: Self.accountInfoClient(setup))
        let launchStateStore = LaunchStateStore(
            accountStore: accountStore,
            authSubscriptionSyncUseCase: AuthSubscriptionSyncUseCase(
                accountStore: accountStore,
                cohabitantStore: CohabitantStore(),
                subscriptionStore: SubscriptionStore(),
                houseworkManager: HouseworkManager(houseworkClient: .previewValue)
            )
        )
        launch = AppLaunchViewModel(
            launchStateStore: launchStateStore,
            forceUpdateStore: ForceUpdateStore(isForceUpdateRequired: setup.isForceUpdateRequired),
            maintenanceStore: MaintenanceStore(isUnderMaintenance: setup.isUnderMaintenance),
            tasks: tasks
        )
        self.accountAuthStore = accountAuthStore
        self.accountStore = accountStore
        self.makeOnboarding = makeOnboarding
        self.tasks = tasks
    }

    /// 最初の認証を反映し、以降の変化を見張る
    func start() {
        launch.send(.authChanged(accountAuthStore.currentAuth))
        // サインインしていなければ、ここで説明画面になっている
        syncScreens()
        observe(value: { self.accountAuthStore.currentAuth }, onChange: { self.launch.send(.authChanged($0)) })
        observe(value: { self.accountStore.account }, onChange: { self.launch.send(.accountChanged($0)) })
        observe(value: { self.launch.launchState }, onChange: { _ in self.syncScreens() })
        observe(value: { self.launch.accountLoadFailure }, onChange: { _ in self.deliverAccountLoadFailure() })
    }

    /// シナリオを閉じたら、見張るのをやめる
    func stop() {
        isStopped = true
    }

}

private extension FixtureAppLaunchHost {

    /// 登録済みのアカウント。Apple IDのアカウント`own`はいつも、匿名のアカウントはシナリオが決めたときだけある
    static func accountInfoClient(_ setup: AppLaunchSetup) -> AccountInfoClient {
        let ownAccount = Scenario.account
        let anonymousAccount = setup.joinsAnonymousAccount
            ? Account(
                id: FixtureAuthBackend.anonymousAccountId,
                userName: "とくめい",
                cohabitantId: ownAccount.cohabitantId
            )
            : nil
        return AccountInfoClient(fetch: { [fails = setup.failsAccountLoad] id in
            if fails {
                throw DomainError.noNetwork
            }
            return [ownAccount, anonymousAccount].compactMap(\.self).first { $0.id == id }
        })
    }

    /// iOSのRootViewの`onChange`と同じく、値が変わるたびに`onChange`を呼ぶ
    /// - Note: 変化は、変えた処理（追跡中のTask）の中で同期的に届く。そこで追跡に載せ、行動テストの`settle()`が待てるようにする
    func observe<Value>(value: @escaping @MainActor () -> Value, onChange: @escaping @MainActor (Value) -> Void) {
        withObservationTracking {
            _ = value()
        } onChange: {
            MainActor.assumeIsolated {
                self.tasks.run {
                    guard !self.isStopped else { return }
                    onChange(value())
                    self.observe(value: value, onChange: onChange)
                }
            }
        }
    }

    /// 説明画面・オンボーディングに入ったら作り、出なくなったら手放す
    func syncScreens() {
        if launch.launchState == .notLoggedIn {
            if welcome == nil {
                welcome = makeWelcome()
                deliverAccountLoadFailure()
            }
        } else {
            welcome = nil
        }
        guard case let .preLoggedIn(auth) = launch.launchState else {
            onboarding = nil
            return
        }
        // Apple連携で匿名でなくなっても、同じユーザーのオンボーディングはそのまま続ける
        guard onboarding == nil else { return }
        onboarding = makeOnboarding(auth, accountAuthStore) { context in
            self.launch.send(.launchStateRequested(.entered(context)))
        }
    }

    func makeWelcome() -> WelcomeViewModel {
        let welcome = WelcomeViewModel(
            accountAuthStore: accountAuthStore,
            cohabitantInvitationClient: .init(fetch: { _ in .init(inviterName: nil, expiresAt: Scenario.now) }),
            tasks: tasks
        )
        // iOSでは表示した直後の`.task(id:)`で、保持している招待トークンを送る（このシナリオでは招待リンクを開いていない）
        welcome.send(.invitationTokenChanged(nil))
        return welcome
    }

    /// iOSの説明画面と同じく、アカウントの取得の失敗を受け取ったら表示に反映し、受け取ったことを伝える
    func deliverAccountLoadFailure() {
        guard let welcome, let failure = launch.accountLoadFailure else { return }
        welcome.send(.accountLoadFailed(failure))
        launch.send(.accountLoadFailureReceived)
    }

}
