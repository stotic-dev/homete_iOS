//
//  FixtureSettingScreens.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain
import HometeIntrospection

/// 設定画面から開く画面の作り方。それぞれの画面を一番下に出すシナリオと同じ作り方で作る（doc/adr/0086）
///
/// iOSで設定画面と同じ実体を使うもの（アカウント・認証・問い合わせの一覧・サブスクリプション）は、設定画面と共有する
@MainActor
final class FixtureSettingScreens: SettingScreensProviding {

    /// 設定画面と共有するStoreと、その裏の代役
    struct Shared {

        let accountStore: AccountStore
        let accountAuthStore: AccountAuthStore
        let inquiryClient: InquiryClient
        let inquiryListStore: InquiryListStore
        let purchaseBackend: FixturePurchaseBackend
        let subscriptionStore: SubscriptionStore

    }

    /// 設定画面。設定画面のViewModelを作った後に結び付ける
    var setting: SettingViewModel?

    private let shared: Shared
    private let scenario: Scenario
    private let tasks: TaskTracker
    private let lifetime: ScenarioLifetime
    private let requestIds = RequestIdSequence()
    /// 開いている画面のうち、自分で閉じたことを確かめる画面
    private var notification: FixtureSettingNotificationHost?
    private var houseworkTemplate: HouseworkTemplateViewModel?
    private var frequentHousework: FrequentHouseworkManagementViewModel?
    // 開いた画面を閉じても、iOSで残るもの（端末・サーバーの保存先、タブの画面が持つStore）。
    // 開くたびに作るのは画面のViewModelとHostだけにし、これらは設定画面と同じ間使い続ける

    /// 通知の許可と設定（OS・UserDefaults）
    private let notificationStorage = SettingNotificationStorage(.init(permission: .authorized))
    /// アプリの評価の記録と、デバッグメニューから起こしたこと
    private let debugMenuStorage = DebugMenuStorage(now: Scenario.now)
    /// テンプレート・いつもの家事の保存先とStore。iOSではタブの画面が持つ
    private lazy var houseworkTemplateStorage = scenario.makeHouseworkTemplateStorage(.init(hasTemplate: false))
    private lazy var frequentHouseworkStorage = scenario.makeFrequentHouseworkStorage(
        .init(),
        tasks: tasks,
        lifetime: lifetime
    )

    init(shared: Shared, scenario: Scenario, tasks: TaskTracker, lifetime: ScenarioLifetime) {
        self.shared = shared
        self.scenario = scenario
        self.tasks = tasks
        self.lifetime = lifetime
    }

    func pushedScreen(_ destination: SettingDestination) -> PushedScreen {
        switch destination {
        case .notification:
            let host = FixtureSettingNotificationHost(
                storage: notificationStorage,
                calendar: Scenario.calendar,
                now: Scenario.now,
                tasks: tasks
            )
            host.notification.send(.appeared)
            notification = host
            return PushedScreen(root: .setting(.notification(host)))

        case .subscriptionManagement:
            let host = FixtureSubscriptionManagementHost(
                accountId: Scenario.account.id,
                subscriptionStore: shared.subscriptionStore,
                backend: shared.purchaseBackend,
                tasks: tasks
            )
            return PushedScreen(root: .subscriptionManagement(host))

        case .inquiryList:
            let host = SettingInquiryHost(
                setting: setting,
                inquiryClient: shared.inquiryClient,
                inquiryListStore: shared.inquiryListStore,
                requestIds: requestIds,
                tasks: tasks
            )
            host.list.send(.appeared)
            return PushedScreen(root: .inquiry(host))

        case .licenseList, .licenseDetail, .inquiryDetail:
            preconditionFailure("ライセンスと問い合わせの詳細は、Introspectionが出す: \(destination)")

        #if DEBUG
        case .debugMenu:
            let host = FixtureDebugMenuHost(setup: .init(), storage: debugMenuStorage, now: Scenario.now, tasks: tasks)
            host.debugMenu.send(.appeared)
            return PushedScreen(root: .setting(.debugMenu(host)))
        #endif
        }
    }

    func fullScreen(_ fullScreen: SettingViewModel.FullScreen) -> AgentSession.Root {
        switch fullScreen {
        case .houseworkTemplate:
            let viewModel = scenario.makeHouseworkTemplateViewModel(
                storage: houseworkTemplateStorage,
                isPremium: shared.subscriptionStore.isPremium,
                tasks: tasks
            )
            houseworkTemplate = viewModel
            return .houseworkTemplate(viewModel)

        case .frequentHousework:
            let viewModel = scenario.makeFrequentHouseworkViewModel(
                storage: frequentHouseworkStorage,
                isPremium: shared.subscriptionStore.isPremium,
                templateDays: houseworkTemplateStorage.listStore.context.houseworkTemplate,
                tasks: tasks
            )
            frequentHousework = viewModel
            return .frequentHousework(viewModel)

        case .paywall:
            let host = SettingPaywallHost(
                purchaseClient: shared.purchaseBackend.purchaseClient,
                subscriptionStore: shared.subscriptionStore,
                tasks: tasks,
                onFinish: { [setting] in setting?.send(.fullScreenDismissed) }
            )
            host.openPaywall()
            return .paywall(host)
        }
    }

    func accountLink() -> AgentSession.Root {
        let host = SettingAccountLinkHost(
            accountAuthStore: shared.accountAuthStore,
            tasks: tasks,
            onFinish: { [setting] in setting?.send(.accountLinkDismissed) }
        )
        host.openAccountLink()
        return .auth(.accountLink(host))
    }

    func profileSetting(_ profileSetting: ProfileSettingViewModel) -> AgentSession.Root {
        .profileSetting(profileSetting, shared.accountStore)
    }

    func syncWithScreens() {
        guard let setting else { return }
        let state = setting.state
        if state.path.last == .notification, notification?.notification.state.isDismissed == true {
            notification = nil
            setting.send(.pathChanged(Array(state.path.dropLast())))
        }
        if isFullScreenDismissed(state.fullScreen) {
            houseworkTemplate = nil
            frequentHousework = nil
            setting.send(.fullScreenDismissed)
        }
        if setting.profileSetting?.state.isFinished == true {
            setting.send(.profileSettingDismissed)
        }
        // iOSでは、設定画面の外から決まる値（ログイン状態・プラン）が変わると`onChange(of: context)`で送る
        let context = SettingViewModel.Context(
            account: shared.accountStore.account ?? setting.context.account,
            isAnonymous: shared.accountAuthStore.currentAuth.result?.isAnonymous ?? setting.context.isAnonymous,
            plan: shared.subscriptionStore.plan,
            isInvitationLinkAvailable: setting.context.isInvitationLinkAvailable
        )
        if context != setting.context {
            setting.send(.contextChanged(context))
        }
    }

}

private extension FixtureSettingScreens {

    func isFullScreenDismissed(_ fullScreen: SettingViewModel.FullScreen?) -> Bool {
        switch fullScreen {
        case .houseworkTemplate:
            houseworkTemplate?.state.isDismissed == true

        case .frequentHousework:
            frequentHousework?.state.isDismissed == true

        // ペイウォールは、閉じたときの`onFinish`で設定画面へ伝える
        case .paywall, .none:
            false
        }
    }

}
