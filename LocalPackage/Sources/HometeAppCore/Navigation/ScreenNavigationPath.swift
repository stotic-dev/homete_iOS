//
//  ScreenNavigationPath.swift
//  LocalPackage
//

import Observation

/// pushで積んだ画面の並び（`NavigationStack(path:)`の`path`）
///
/// iOSでは画面遷移を受け持つViewが`@State`で持ち、`NavigationStack`へ渡す。
/// CLI・行動テストは同じものを読み、積んだ画面を一番下の画面の上に重ねて動かす（doc/adr/0086）。
@Observable
public final class ScreenNavigationPath<Route: Hashable> {

    /// 一番下の画面の次から、一番上の画面までの並び
    public var path: [Route]

    public init(path: [Route] = []) {
        self.path = path
    }

    public func push(_ route: Route) {
        path.append(route)
    }

    /// 一番上の画面を外す（戻るボタン・端からのスワイプ）。何も積んでいなければ何もしない
    public func pop() {
        _ = path.popLast()
    }

}
