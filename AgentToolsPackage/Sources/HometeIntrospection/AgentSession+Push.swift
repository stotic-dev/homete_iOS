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
    public let screens: Set<ScreenName>

    public init(root: AgentSession.Root, screen: ScreenName) {
        self.init(root: root, screens: [screen])
    }

    /// - Parameter screens: 状態によって名前が変わる画面（通知設定と、権限の案内など）は、どの名前でも戻れる
    public init(root: AgentSession.Root, screens: Set<ScreenName>) {
        self.root = root
        self.screens = screens
    }

}

/// 一番下の画面の上に、pushした画面を重ねる（doc/adr/0086）
///
/// iOSで`NavigationStack`がpathの値から画面を作るのと同じく、積んだ値から画面を作り、積んでいる間は同じ画面を使い続ける
@MainActor
final class PushedScreens<Route: Hashable> {

    private let path: @MainActor () -> [Route]
    private let destination: @MainActor (Route) -> PushedScreen
    private var screens: [(route: Route, screen: PushedScreen)] = []

    init(path: @escaping @MainActor () -> [Route], destination: @escaping @MainActor (Route) -> PushedScreen) {
        self.path = path
        self.destination = destination
    }

    /// 今のpathに合わせた、積んだ画面（下から順）。pathの先頭から変わっていない画面は作り直さない
    func current() -> [PushedScreen] {
        let path = path()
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

    /// 積んだ画面を、戻るボタンを押せる層にする
    /// - Parameter pop: 一番上の画面を外す
    func overlays(pop: @escaping @MainActor () -> Void) -> [ScreenOverlay] {
        current().map { screen in
            ScreenOverlay(root: screen.root, presentation: .push, back: .init(screens: screen.screens, perform: pop))
        }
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
        pushing(
            onto: base,
            path: { navigation.path },
            pop: { navigation.pop() },
            destination: destination,
            didPopToBase: didPopToBase
        )
    }

    /// `base`の上に、`path`が返す並びでpushした画面を重ねる。pathを画面のViewModelの`State`で持つ画面（設定画面）に使う
    /// - Parameter pop: 一番上の画面を外す（戻るボタン）
    static func pushing<Route: Hashable>(
        onto base: Self,
        path: @escaping @MainActor () -> [Route],
        pop: @escaping @MainActor () -> Void,
        destination: @escaping @MainActor (Route) -> PushedScreen,
        didPopToBase: @escaping @MainActor () -> Void
    ) -> Self {
        let pushed = PushedScreens(path: path, destination: destination)
        return layering(onto: base, overlays: {
            pushed.overlays {
                pop()
                if pushed.current().isEmpty {
                    didPopToBase()
                }
            }
        })
    }

}
