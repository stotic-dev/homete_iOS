//
//  AppLaunchViewModel.swift
//  LocalPackage
//

import HometeDomain
import Observation

/// アプリの一番下（RootView）で、どの画面を出すか
///
/// 利用を止めているか（メンテナンス・強制アップデート）を先に見て、使えるなら起動の状態（`LaunchState`）で決める。
/// 認証・アカウントの変化を起動の状態へ反映するのは`LaunchStateStore`で、このViewModelは変化を受け渡すだけ
@MainActor
@Observable
public final class AppLaunchViewModel {

    /// 一番下に出す画面
    public enum Screen: Equatable {

        /// メンテナンス中の案内
        case maintenance
        /// 強制アップデートの案内
        case forceUpdate
        /// 起動中
        case launching
        /// ログイン前の説明画面
        case welcome
        /// アカウント登録からのオンボーディング（アカウント未登録）
        case onboarding(AccountAuthResult)
        /// ホーム（タブの画面）
        case home(LoginContext)
        /// 匿名のままグループに参加している。Apple連携を終えるまでホームに入れない
        case accountLink(LoginContext)

    }

    public enum Action: Equatable {

        /// 認証状態が変わった
        case authChanged(AccountAuthInfo)
        /// アカウント情報が変わった
        case accountChanged(Account?)
        /// FCMトークンを受け取った
        case fcmTokenReceived(String)
        /// 画面側の操作で起動の状態を差し替える（オンボーディングを終えてホームに入るときなど）
        case launchStateRequested(LaunchState)
        /// 説明画面が、アカウントの取得の失敗を受け取った
        case accountLoadFailureReceived

    }

    public var screen: Screen {
        switch AppAvailability(
            isUnderMaintenance: maintenanceStore.isUnderMaintenance,
            isForceUpdateRequired: forceUpdateStore.isForceUpdateRequired
        ) {
        case .underMaintenance:
            .maintenance

        case .updateRequired:
            .forceUpdate

        case .available:
            switch launchStateStore.launchState {
            case .launching: .launching
            case .notLoggedIn: .welcome
            case let .preLoggedIn(auth): .onboarding(auth)
            case let .loggedIn(context): .home(context)
            case let .accountLinkRequired(context): .accountLink(context)
            }
        }
    }

    public var launchState: LaunchState {
        launchStateStore.launchState
    }

    /// サインイン後にアカウントを取得できず、説明画面へ戻したときのエラー
    public var accountLoadFailure: DomainError? {
        launchStateStore.accountLoadFailure
    }

    @ObservationIgnored private let launchStateStore: LaunchStateStore
    @ObservationIgnored private let forceUpdateStore: ForceUpdateStore
    @ObservationIgnored private let maintenanceStore: MaintenanceStore
    @ObservationIgnored private let tasks: TaskTracker

    public init(
        launchStateStore: LaunchStateStore,
        forceUpdateStore: ForceUpdateStore,
        maintenanceStore: MaintenanceStore,
        tasks: TaskTracker = TaskTracker()
    ) {
        self.launchStateStore = launchStateStore
        self.forceUpdateStore = forceUpdateStore
        self.maintenanceStore = maintenanceStore
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        switch action {
        case let .authChanged(auth):
            launchStateStore.syncAuthChange(auth)
            waitForSync()

        case let .accountChanged(account):
            launchStateStore.syncAccountChange(account)
            waitForSync()

        case let .fcmTokenReceived(token):
            launchStateStore.receive(fcmToken: token)

        case let .launchStateRequested(launchState):
            launchStateStore.update(launchState)

        case .accountLoadFailureReceived:
            launchStateStore.clearAccountLoadFailure()
        }
    }

}

private extension AppLaunchViewModel {

    /// 反映は`LaunchStateStore`が順番に走らせる。CLI・行動テストが完了を待てるよう、待つ処理を追跡に載せる
    func waitForSync() {
        tasks.run { [launchStateStore] in
            await launchStateStore.waitForSync()
        }
    }

}
