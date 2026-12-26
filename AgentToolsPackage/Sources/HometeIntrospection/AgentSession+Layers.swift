//
//  AgentSession+Layers.swift
//  AgentToolsPackage
//

/// 一番下の画面の上に重ねた画面の1つ（doc/adr/0086）
@MainActor
struct ScreenOverlay {

    /// 下の画面へ戻るボタン。積んだ画面が自分で閉じる操作を持つ（全画面・シートの閉じるボタン）なら`nil`
    struct Back {

        /// その画面の上にシート・アラートを出していないときの名前。この名前のときだけ、戻るボタンを押せる
        let screens: Set<ScreenName>
        let perform: @MainActor () -> Void

    }

    let root: AgentSession.Root
    let presentation: ScreenLayer.Presentation
    let back: Back?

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
                guard let top = overlays().last else { return base.actions(introspector) }
                let actions = top.root.actions(introspector)
                // 一番上の画面がシート・アラートを出している間は、戻るボタンは押せない
                guard let back = top.back, back.screens.contains(top.root.screen(introspector)) else { return actions }
                return actions + [
                    AppIntrospector.AvailableAction("back", summary: "戻るボタンを押す（pushした画面を閉じる）") { _ in
                        back.perform()
                    },
                ]
            },
            didSettle: { introspector in
                didSettle?(introspector)
                (overlays().last?.root ?? base).didSettle?(introspector)
            }
        )
    }

}
