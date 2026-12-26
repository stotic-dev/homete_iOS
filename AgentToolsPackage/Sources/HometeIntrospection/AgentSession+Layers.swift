//
//  AgentSession+Layers.swift
//  AgentToolsPackage
//

/// 一番下の画面の上に重ねた画面の1つ（doc/adr/0086）
@MainActor
struct ScreenOverlay {

    let root: AgentSession.Root
    let presentation: ScreenLayer.Presentation
    /// 下の画面へ戻るボタン。積んだ画面が自分で閉じる操作を持つ（全画面・シートの閉じるボタン）なら`nil`
    var back: (@MainActor () -> Void)?
    /// シートを下へスワイプして閉じる。スワイプで閉じられないシート・シートでない画面は`nil`
    var swipeToDismiss: (@MainActor () -> Void)?

}

@MainActor
extension AgentSession.Root {

    /// `base`の上に、`overlays`が返す画面を下から順に重ねる
    ///
    /// 何も重ねていなければ`base`のまま。重ねていれば、一番上の画面の状態・操作に、画面の並び（`screenStack`）と戻る操作を足す
    /// - Parameter didSettle: 処理が終わった後に進める処理。一番上の画面の`didSettle`より先に呼ぶ
    static func layering(
        onto base: Self,
        overlays: @escaping @MainActor () -> [ScreenOverlay],
        didSettle: (@MainActor (AppIntrospector) -> Void)? = nil
    ) -> Self {
        Self(
            screen: { introspector in
                (overlays().last?.root ?? base).screen(introspector)
            },
            snapshot: { introspector, actions in
                let layers = overlays()
                guard let top = layers.last else { return base.snapshot(introspector, actions) }
                var snapshot = top.root.snapshot(introspector, actions)
                snapshot.screenStack = [ScreenLayer(screen: base.screen(introspector), presentation: .root)]
                    + layers.map { ScreenLayer(screen: $0.root.screen(introspector), presentation: $0.presentation) }
                return snapshot
            },
            actions: { introspector in
                // 操作で開いた画面は、操作のすぐ後に作る（一番上の画面の名前を求めると、その中で積んだ画面も作る）。
                // 開いた直後に始める読み込みを、操作の後の`settle()`で待てるようにする
                let materialize: @MainActor () -> Void = {
                    _ = (overlays().last?.root ?? base).screen(introspector)
                }
                guard let top = overlays().last else {
                    return base.actions(introspector).map { $0.followed(by: materialize) }
                }
                var actions = top.root.actions(introspector).map { $0.followed(by: materialize) }
                // 一番上の画面がシート・アラート・確認を出している間などは、戻るボタンは押せず、スワイプでも閉じない。
                // 画面の名前はアラート中も変わらないので、押せるかは画面自身に答えさせる
                guard top.root.canGoBack?(introspector) == true else { return actions }
                if let back = top.back {
                    actions.append(AppIntrospector.AvailableAction("back", summary: "戻るボタンを押す（pushした画面を閉じる）") { _ in
                        back()
                    })
                }
                if let swipe = top.swipeToDismiss {
                    actions.append(AppIntrospector.AvailableAction("dismiss", summary: "シートを下へスワイプして閉じる") { _ in
                        swipe()
                    })
                }
                return actions
            },
            didSettle: { introspector in
                didSettle?(introspector)
                (overlays().last?.root ?? base).didSettle?(introspector)
            },
            canGoBack: base.canGoBack,
            // 重ねた画面が無ければ一番下の画面が、pushした画面なら一番上の画面が答える（pushした画面ではタブバーは出たまま）。
            // 全画面・シートで出した画面はタブバーごと覆う
            coversTabBar: { introspector in
                guard let top = overlays().last else { return base.coversTabBar?(introspector) ?? true }
                guard top.presentation == .push else { return true }
                return top.root.coversTabBar?(introspector) ?? true
            },
            visibleLifecycles: { visibleLifecycles(base: base, overlays: overlays(), introspector: $0) }
        )
    }

    /// 上から順に見ていき、シートの下だけは見えたままにする（pushした画面・全画面の下は隠れる）
    private static func visibleLifecycles(
        base: Self,
        overlays: [ScreenOverlay],
        introspector: AppIntrospector
    ) -> [ScreenLifecycle] {
        var lifecycles: [ScreenLifecycle] = []
        for layer in overlays.reversed() {
            lifecycles += layer.root.visibleLifecycles?(introspector) ?? []
            guard layer.presentation == .sheet else { return lifecycles }
        }
        return lifecycles + (base.visibleLifecycles?(introspector) ?? [])
    }

}

private extension AppIntrospector.AvailableAction {

    /// 操作の後に`next`を続ける
    func followed(by next: @escaping @MainActor () -> Void) -> Self {
        Self(
            descriptor.name,
            summary: descriptor.summary,
            arguments: descriptor.arguments
        ) { arguments throws(IntrospectionError) in
            try run(arguments)
            next()
        }
    }

}
