//
//  FixtureAppLaunchHost.swift
//  AgentToolsPackage
//

import Foundation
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
        OnboardingSharedStores,
        _ onFinish: @escaping @MainActor (LoginContext) -> Void
    ) -> OnboardingSession
    /// ホームに入ったときのタブの画面を作る。招待リンクのStoreとアカウントのStoreは、iOSと同じくオンボーディングと共有するものを渡す
    typealias MakeHome = @MainActor (
        LoginContext,
        _ pendingInvitationStore: PendingInvitationStore,
        _ accountStore: AccountStore
    ) -> FixtureAppTabHost

    let launch: AppLaunchViewModel
    private(set) var welcome: WelcomeViewModel?
    let accountAuthStore: AccountAuthStore
    private(set) var onboarding: OnboardingSession?
    private var appTab: FixtureAppTabHost?
    var home: (any AppTabHosting)? {
        appTab
    }

    private let accountStore: AccountStore
    /// アカウントの保存先。起動の状態の取得と、オンボーディングの登録で同じものを使う
    private let accountBackend: FixtureAccountBackend
    /// iOSでオンボーディングと共有しているStore
    private let sharedStores: OnboardingSharedStores
    private let makeOnboarding: MakeOnboarding
    private let makeHome: MakeHome
    private let tasks: TaskTracker
    private var isStopped = false

    /// - Parameters:
    ///   - accountAuthClient: 認証のStoreと同じバックエンドのClient。iOSと同じく、アカウントを取得できなかったときのサインアウトが認証のStoreに届く
    init(
        setup: AppLaunchSetup,
        accountAuthStore: AccountAuthStore,
        accountAuthClient: AccountAuthClient,
        makeOnboarding: @escaping MakeOnboarding,
        makeHome: @escaping MakeHome,
        tasks: TaskTracker
    ) {
        let accountBackend = Self.makeAccountBackend(setup)
        let accountStore = AccountStore(accountInfoClient: accountBackend.client)
        let sentInvitationStore = SentInvitationStore()
        let authSubscriptionSyncUseCase = AuthSubscriptionSyncUseCase(
            accountStore: accountStore,
            cohabitantStore: CohabitantStore(),
            subscriptionStore: SubscriptionStore(),
            houseworkManager: HouseworkManager(houseworkClient: .previewValue),
            sentInvitationStore: sentInvitationStore
        )
        let launchStateStore = LaunchStateStore(
            accountStore: accountStore,
            authSubscriptionSyncUseCase: authSubscriptionSyncUseCase,
            accountAuthClient: accountAuthClient
        )
        launch = AppLaunchViewModel(
            launchStateStore: launchStateStore,
            forceUpdateStore: ForceUpdateStore(isForceUpdateRequired: setup.isForceUpdateRequired),
            maintenanceStore: MaintenanceStore(isUnderMaintenance: setup.isUnderMaintenance),
            tasks: tasks
        )
        self.accountAuthStore = accountAuthStore
        self.accountStore = accountStore
        self.accountBackend = accountBackend
        sharedStores = .init(
            accountAuthStore: accountAuthStore,
            accountStore: accountStore,
            sentInvitationStore: sentInvitationStore,
            pendingInvitationStore: PendingInvitationStore(),
            authSubscriptionSyncUseCase: authSubscriptionSyncUseCase
        )
        self.makeOnboarding = makeOnboarding
        self.makeHome = makeHome
        self.tasks = tasks
    }

    /// 最初の認証を反映し、以降の変化を見張る
    func start() {
        launch.send(.authChanged(accountAuthStore.currentAuth))
        // サインインしていなければ、ここで説明画面になっている
        syncScreens()
        observe(value: { self.accountAuthStore.currentAuth }, onChange: { self.launch.send(.authChanged($0)) })
        observe(value: { self.accountStore.account }, onChange: { account in
            self.saveCohabitantId(of: account)
            self.launch.send(.accountChanged(account))
        })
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
    static func makeAccountBackend(_ setup: AppLaunchSetup) -> FixtureAccountBackend {
        let anonymousAccount = setup.joinsAnonymousAccount
            ? Account(
                id: FixtureAuthBackend.anonymousAccountId,
                userName: "とくめい",
                cohabitantId: Scenario.account.cohabitantId
            )
            : nil
        let ownAccount = setup.ownAccountHasCohabitant
            ? Scenario.account
            : Account(id: Scenario.account.id, userName: Scenario.account.userName, cohabitantId: nil)
        return FixtureAccountBackend(
            accounts: [ownAccount, anonymousAccount].compactMap(\.self),
            fetchFailures: setup.accountLoadFailures
        )
    }

    /// iOSでは、P2Pでの登録・招待への参加のFunctionsがサーバー側でアカウントにグループを書き、画面はStoreにも反映する。
    /// オンボーディングの代役の画面はStoreにだけ反映するので、サーバー側の書き込みをここで保存先に移す
    func saveCohabitantId(of account: Account?) {
        guard let account, let cohabitantId = account.cohabitantId else { return }
        accountBackend.applyCohabitantId(cohabitantId, accountId: account.id)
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

    /// 説明画面・オンボーディング・ホームに入ったら作り、出なくなったら手放す
    func syncScreens() {
        syncHome()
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
        onboarding = makeOnboarding(auth, sharedStores) { context in
            self.launch.send(.launchStateRequested(.entered(context)))
        }
    }

    /// iOSのRootViewは、ログイン状態が変わってもホームのタブの画面を作り直さず、新しいログイン状態を渡す
    func syncHome() {
        guard case let .home(context) = launch.screen else {
            appTab = nil
            return
        }
        if let appTab {
            appTab.update(context)
        } else {
            appTab = makeHome(context, sharedStores.pendingInvitationStore, accountStore)
        }
    }

    func makeWelcome() -> WelcomeViewModel {
        let welcome = WelcomeViewModel(
            accountAuthStore: accountAuthStore,
            cohabitantInvitationClient: .init(fetch: { _ in .init(inviterName: nil, expiresAt: Scenario.now) }),
            tasks: tasks
        )
        // iOSでは表示した直後の`.task(id:)`で、保持している招待トークンを送る（オンボーディングと共有するStoreが持つ。このシナリオでは招待リンクを開いていない）
        welcome.send(.invitationTokenChanged(sharedStores.pendingInvitationStore.pendingToken))
        return welcome
    }

    /// iOSの説明画面と同じく、アカウントの取得の失敗を受け取ったら表示に反映し、受け取ったことを伝える
    func deliverAccountLoadFailure() {
        guard let welcome, let failure = launch.accountLoadFailure else { return }
        welcome.send(.accountLoadFailed(failure))
        launch.send(.accountLoadFailureReceived)
    }

}
