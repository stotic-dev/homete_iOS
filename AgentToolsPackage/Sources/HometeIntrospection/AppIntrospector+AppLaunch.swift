//
//  AppIntrospector+AppLaunch.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// アプリの一番下（RootView）。説明画面・オンボーディングでは、それぞれの画面の操作をそのまま並べる
extension AppIntrospector {

    func appLaunchSnapshot(_ host: any AppLaunchHosting, actions: [ActionDescriptor]) -> AppSnapshot {
        var snapshot = appLaunchAuthRoot(host).map { authSnapshot($0, actions: actions) }
            ?? appLaunchHome(host).map { $0.snapshot(self, actions) }
            ?? AppSnapshot(currentScreen: currentScreen, availableActions: actions)
        snapshot.appLaunch = AppLaunchSnapshot(host.launch)
        return snapshot
    }

    func appLaunchScreen(_ host: any AppLaunchHosting) -> ScreenName {
        if let root = appLaunchAuthRoot(host) {
            return authScreen(root)
        }
        if let home = appLaunchHome(host) {
            return home.screen(self)
        }
        return switch host.launch.screen {
        case .maintenance: .launchMaintenance
        case .forceUpdate: .launchForceUpdate
        case .home: .launchHome
        case .accountLink: .launchAccountLink
        // 説明画面・オンボーディングは`appLaunchAuthRoot`が返す。画面を作る前の一瞬だけここに来る
        case .launching, .welcome, .onboarding: .launching
        }
    }

    /// ホームでは、タブの画面の操作をそのまま並べる。メンテナンス・強制アップデートの案内、起動中、
    /// Apple連携の画面の中身は、ここでは動かさない（Apple連携は`account-link-required`のシナリオで動かす）
    func appLaunchActions(_ host: any AppLaunchHosting) -> [AvailableAction] {
        appLaunchAuthRoot(host).map(authActions) ?? appLaunchHome(host).map { $0.actions(self) } ?? []
    }

}

private extension AppIntrospector {

    /// ホームに入っているときの、タブの画面
    func appLaunchHome(_ host: any AppLaunchHosting) -> AgentSession.Root? {
        guard case .home = host.launch.screen else { return nil }
        return host.home.map(AgentSession.Root.appTab)
    }

    /// 説明画面・オンボーディングを出しているときの、認証まわりの画面
    func appLaunchAuthRoot(_ host: any AppLaunchHosting) -> AgentSession.AuthRoot? {
        switch host.launch.screen {
        case .welcome:
            host.welcome.map { .welcome($0, host.accountAuthStore) }

        case .onboarding:
            host.onboarding.map { .onboarding($0) }

        case .maintenance, .forceUpdate, .launching, .home, .accountLink:
            nil
        }
    }

}

@MainActor
public extension AgentSession.Root {

    /// アプリの一番下（RootView）。起動の状態から、どの画面に入るかを決める
    static func appLaunch(_ host: any AppLaunchHosting) -> Self {
        Self(
            screen: { $0.appLaunchScreen(host) },
            snapshot: { $0.appLaunchSnapshot(host, actions: $1) },
            actions: { $0.appLaunchActions(host) },
            didSettle: { introspector in
                guard case .home = host.launch.screen, let home = host.home else { return }
                AgentSession.Root.appTab(home).didSettle?(introspector)
            },
            visibleLifecycles: { introspector in
                guard case .home = host.launch.screen, let home = host.home else { return [] }
                return AgentSession.Root.appTab(home).visibleLifecycles?(introspector) ?? []
            }
        )
    }

}
