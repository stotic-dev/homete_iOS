//
//  AppIntrospector+AppTab.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// ログイン後のタブの画面。選んでいるタブの中身の操作に、タブの切り替えと招待リンクを開く操作を足す（doc/adr/0086）
extension AppIntrospector {

    static let appTabActionNames: Set<String> = ["selectAppTab", "openJoin"]

    func appTabScreen(_ host: any AppTabHosting) -> ScreenName {
        host.join == nil ? selectedTabRoot(host).screen(self) : .cohabitantJoin
    }

    func appTabSnapshot(_ host: any AppTabHosting, actions: [ActionDescriptor]) -> AppSnapshot {
        let root = selectedTabRoot(host)
        guard let join = host.join else {
            var snapshot = root.snapshot(self, actions)
            snapshot.appTab = AppTabSnapshot(host.tab)
            return snapshot
        }
        // iOSでは参加の画面を`fullScreenCover`でタブの画面ごと覆う。下にpushした画面があれば、その上に重ねる
        let below = root.snapshot(self, [])
        var snapshot = AppSnapshot(
            currentScreen: .cohabitantJoin,
            availableActions: actions,
            cohabitantJoin: CohabitantJoinSnapshot(join)
        )
        // 下の画面の`currentScreen`はセッションの一番上の画面（参加の画面）になるので、画面の名前は下の画面に求める
        snapshot.screenStack = (below.screenStack ?? [ScreenLayer(screen: root.screen(self), presentation: .root)])
            + [ScreenLayer(screen: .cohabitantJoin, presentation: .fullScreen)]
        snapshot.appTab = AppTabSnapshot(host.tab)
        return snapshot
    }

    func appTabActions(_ host: any AppTabHosting) -> [AvailableAction] {
        if let join = host.join {
            return cohabitantJoinActions(join)
        }
        let root = selectedTabRoot(host)
        let actions = root.actions(self)
        // タブの中身が全画面・シート・アラートを出している間は、タブバーを押せない。
        // 覆っているかはタブの中身が答える（答えない画面は覆っているとみなす）
        guard root.coversTabBar?(self) == false else { return actions }
        return actions + [selectTabAction(host), openJoinAction(host)]
    }

}

private extension AppIntrospector {

    func selectedTabRoot(_ host: any AppTabHosting) -> AgentSession.Root {
        host.tabRoot(host.tab.state.selectedTab)
    }

    /// タブバーで、選んでいないタブを押す
    ///
    /// iOSでは選んでいるタブをもう一度押すと、そのタブの画面を一番上まで戻す。CLIではまだ再現しないので、選んでいないタブだけ受け付ける
    func selectTabAction(_ host: any AppTabHosting) -> AvailableAction {
        let tab = host.tab
        let other: TabType = tab.state.selectedTab == .dashboard ? .homework : .dashboard
        return AvailableAction(
            "selectAppTab",
            summary: "タブバーで選んでいないタブを押す（`dashboard`・`homework`）",
            arguments: ["tab"]
        ) { arguments throws(IntrospectionError) in
            let name = arguments["tab", default: ""]
            guard name == other.snapshotName else {
                throw IntrospectionError(code: .invalidArguments, message: "tab には選んでいないタブ \(other.snapshotName) を指定する")
            }
            let leaving = host.tabRoot(tab.state.selectedTab)
            let returning = host.madeTabRoot(other)
            tab.send(.tabSelected(other))
            leaving.tabVisibilityChanged?(self, false)
            if let returning {
                returning.tabVisibilityChanged?(self, true)
            } else {
                // 初めて選んだタブの中身は、ここで作って読み込みを始める（操作の後の`settle()`で待てるように）。
                // 作るときに、出たときと同じ処理を始める
                _ = host.tabRoot(other)
            }
        }
    }

    func openJoinAction(_ host: any AppTabHosting) -> AvailableAction {
        AvailableAction("openJoin", summary: "招待リンクを開く（グループに参加する画面を全画面で出す）") { _ in
            host.openInvitationLink()
        }
    }

}

@MainActor
public extension AgentSession.Root {

    /// グループに参加していないときのホームの中身。iOSの未登録のホームはまだViewModelになっていないので、中身は動かさない
    static func unregisteredHome() -> Self {
        Self(
            screen: { _ in .launchHome },
            snapshot: { _, actions in AppSnapshot(currentScreen: .launchHome, availableActions: actions) },
            actions: { _ in [] },
            coversTabBar: { _ in false }
        )
    }

    /// ログイン後のタブの画面
    static func appTab(_ host: any AppTabHosting) -> Self {
        Self(
            screen: { $0.appTabScreen(host) },
            snapshot: { $0.appTabSnapshot(host, actions: $1) },
            actions: { $0.appTabActions(host) },
            didSettle: { introspector in
                guard host.join == nil else { return }
                host.tabRoot(host.tab.state.selectedTab).didSettle?(introspector)
            }
        )
    }

}
