//
//  AgentSession+Push.swift
//  AgentToolsPackage
//

import HometeAppCore

/// pushで開いた画面。`root`は、その画面を一番下に出したときと同じ作り方で作る
@MainActor
public struct PushedScreen {

    public let root: AgentSession.Root
    /// その画面の上にシートなどを出していないときの名前。この名前のときだけ、戻る操作を並べる
    public let screen: ScreenName

    public init(root: AgentSession.Root, screen: ScreenName) {
        self.root = root
        self.screen = screen
    }

}

/// 一番下の画面の上に、`ScreenNavigationPath`でpushした画面を重ねる（doc/adr/0086）
///
/// iOSで`NavigationStack`がpathの値から画面を作るのと同じく、積んだ値から画面を作り、積んでいる間は同じ画面を使い続ける
@MainActor
final class PushedScreens<Route: Hashable> {

    private let navigation: ScreenNavigationPath<Route>
    private let destination: @MainActor (Route) -> PushedScreen
    private var screens: [(route: Route, screen: PushedScreen)] = []

    init(navigation: ScreenNavigationPath<Route>, destination: @escaping @MainActor (Route) -> PushedScreen) {
        self.navigation = navigation
        self.destination = destination
    }

    /// 今のpathに合わせた、積んだ画面（下から順）。pathの先頭から変わっていない画面は作り直さない
    func current() -> [PushedScreen] {
        let path = navigation.path
        var kept = 0
        while kept < min(screens.count, path.count), screens[kept].route == path[kept] {
            kept += 1
        }
        screens.removeLast(screens.count - kept)
        for route in path.dropFirst(kept) {
            screens.append((route, destination(route)))
        }
        return screens.map(\.screen)
    }

    func pop() {
        navigation.pop()
    }

}

@MainActor
extension AgentSession.Root {

    /// `base`の上に、`navigation`でpushした画面を重ねる
    ///
    /// 何も積んでいなければ`base`のまま。積んでいれば、一番上の画面の状態・操作に、画面の並び（`screenStack`）と戻る操作を足す
    /// - Parameter didPopToBase: 戻って`base`が出たときの処理（iOSの`onAppear`にあたるもの）
    static func pushing<Route: Hashable>(
        onto base: Self,
        navigation: ScreenNavigationPath<Route>,
        destination: @escaping @MainActor (Route) -> PushedScreen,
        didPopToBase: @escaping @MainActor () -> Void
    ) -> Self {
        let pushed = PushedScreens(navigation: navigation, destination: destination)
        return Self(
            screen: { introspector in
                (pushed.current().last?.root ?? base).screen(introspector)
            },
            snapshot: { introspector, actions in
                let screens = pushed.current()
                guard let top = screens.last else { return base.snapshot(introspector, actions) }
                var snapshot = top.root.snapshot(introspector, actions)
                snapshot.screenStack = [ScreenLayer(screen: base.screen(introspector), presentation: .root)]
                    + screens.map { ScreenLayer(screen: $0.root.screen(introspector), presentation: .push) }
                return snapshot
            },
            actions: { introspector in
                guard let top = pushed.current().last else { return base.actions(introspector) }
                let actions = top.root.actions(introspector)
                // 一番上の画面がシート・アラートを出している間は、戻るボタンは押せない
                guard top.root.screen(introspector) == top.screen else { return actions }
                return actions + [
                    AppIntrospector.AvailableAction("back", summary: "戻るボタンを押す（pushした画面を閉じる）") { _ in
                        pushed.pop()
                        if pushed.current().isEmpty {
                            didPopToBase()
                        }
                    },
                ]
            },
            didSettle: { introspector in
                (pushed.current().last?.root ?? base).didSettle?(introspector)
            }
        )
    }

}
