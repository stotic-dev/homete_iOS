//
//  AgentSession+Push.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// pushで開いた画面。`root`は、その画面を一番下に出したときと同じ作り方で作る
@MainActor
public struct PushedScreen {

    /// 戻る操作を並べるかは、この画面の`canGoBack`が決める
    public let root: AgentSession.Root

    public init(root: AgentSession.Root) {
        self.root = root
    }

}

/// pushした値から開く画面を作る（iOSの`navigationDestination`）
///
/// 2つ目の引数は、開いた画面が自分で閉じたとき（家事詳細の戻るボタン・やらないにした後など）に呼ぶ、一番上の画面を外す処理
public typealias PushDestination<Route> = @MainActor (Route, _ pop: @escaping @MainActor () -> Void) -> PushedScreen

/// 一番下の画面の上に、pushした画面を重ねる（doc/adr/0086）
///
/// iOSで`NavigationStack`がpathの値から画面を作るのと同じく、積んだ値から画面を作り、積んでいる間は同じ画面を使い続ける
@MainActor
final class PushedScreens<Route: Hashable> {

    private let path: @MainActor () -> [Route]
    private let popLast: @MainActor () -> Void
    private let destination: PushDestination<Route>
    private let didPopToBase: (@MainActor () -> Void)?
    private var screens: [(route: Route, screen: PushedScreen)] = []

    init(
        path: @escaping @MainActor () -> [Route],
        pop: @escaping @MainActor () -> Void,
        destination: @escaping PushDestination<Route>,
        didPopToBase: (@MainActor () -> Void)?
    ) {
        self.path = path
        popLast = pop
        self.destination = destination
        self.didPopToBase = didPopToBase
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
            screens.append((route, destination(route) { [weak self] in self?.pop() }))
        }
        return screens.map(\.screen)
    }

    /// 一番上の画面を外す。戻って一番下の画面が出たら`didPopToBase`を呼ぶ
    func pop() {
        popLast()
        if path().isEmpty {
            didPopToBase?()
        }
    }

}

@MainActor
extension AgentSession.Root {

    /// `base`の上に、`navigation`でpushした画面を重ねる
    /// - Parameter didPopToBase: 戻って`base`が出たときの処理（iOSの`onAppear`にあたるもの）
    static func pushing<Route: Hashable>(
        onto base: Self,
        navigation: ScreenNavigationPath<Route>,
        destination: @escaping PushDestination<Route>,
        didPopToBase: @escaping @MainActor () -> Void
    ) -> Self {
        .pushing(
            onto: base,
            path: { navigation.path },
            pop: { navigation.pop() },
            destination: destination,
            didPopToBase: didPopToBase
        )
    }

    /// `base`の上に、`path`の値でpushした画面を重ねる。pathをViewModelの状態で持つ画面（家事ボードなど）に使う
    ///
    /// 何も積んでいなければ`base`のまま。積んでいれば、一番上の画面の状態・操作に、画面の並び（`screenStack`）と戻る操作を足す。
    /// 積んだ画面が自分の戻る操作（`back`）を持っていれば（家事詳細）、そちらを使い、閉じたら`pop`を呼んでもらう
    /// - Parameters:
    ///   - pop: 一番上の画面を外す（iOSの戻るボタンで`NavigationStack`がpathを縮めるのにあたる）
    ///   - didPopToBase: 戻って`base`が出たときの処理（iOSの`onAppear`にあたるもの）
    static func pushing<Route: Hashable>(
        onto base: Self,
        path: @escaping @MainActor () -> [Route],
        pop: @escaping @MainActor () -> Void,
        destination: @escaping PushDestination<Route>,
        didPopToBase: (@MainActor () -> Void)? = nil
    ) -> Self {
        let pushed = PushedScreens(path: path, pop: pop, destination: destination, didPopToBase: didPopToBase)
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
                // 一番上の画面がシート・アラート・確認を出している間などは、戻るボタンは押せない。
                // 画面の名前はアラート中も変わらないので、押せるかは画面自身に答えさせる
                guard top.root.canGoBack?(introspector) == true else { return actions }
                return actions + [
                    AppIntrospector.AvailableAction("back", summary: "戻るボタンを押す（pushした画面を閉じる）") { _ in
                        pushed.pop()
                    },
                ]
            },
            didSettle: { introspector in
                (pushed.current().last?.root ?? base).didSettle?(introspector)
            },
            // pushした画面があれば、一番上の画面が答える（pushした画面ではタブバーは出たまま）
            coversTabBar: { introspector in
                (pushed.current().last?.root ?? base).coversTabBar?(introspector) ?? true
            }
        )
    }

}

extension AppIntrospector {

    /// 家事の行を押して家事詳細をpushする操作。並んでいる家事があるときだけ並べる
    static func openHouseworkDetailActions(
        _ name: String,
        summary: String,
        items: [HouseworkBoardItem],
        open: @escaping @MainActor (HouseworkBoardItem) -> Void
    ) -> [AvailableAction] {
        guard !items.isEmpty else { return [] }
        return [
            AvailableAction(name, summary: summary, arguments: ["id"]) { arguments throws(IntrospectionError) in
                let id = arguments["id", default: ""]
                guard let item = items.first(where: { $0.id == id }) else {
                    throw IntrospectionError(
                        code: .invalidArguments,
                        message: "id \(id) の家事は並んでいません（\(items.map(\.id).joined(separator: "・"))）"
                    )
                }
                open(item)
            },
        ]
    }

}
