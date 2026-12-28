//
//  AppIntrospector+CohabitantJoin.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

// MARK: - 招待リンクからグループに参加する画面

extension AppIntrospector {

    static let cohabitantJoinActionNames: Set<String> = ["openJoin", "join", "close"]

    func cohabitantJoinScreen(_ host: any CohabitantJoinHosting) -> ScreenName {
        host.join == nil ? .cohabitantJoinHost : .cohabitantJoin
    }

    func cohabitantJoinSnapshot(_ host: any CohabitantJoinHosting, actions: [ActionDescriptor]) -> AppSnapshot {
        AppSnapshot(
            currentScreen: cohabitantJoinScreen(host),
            availableActions: actions,
            cohabitantJoinHost: CohabitantJoinHostSnapshot(host),
            cohabitantJoin: host.join.map(CohabitantJoinSnapshot.init)
        )
    }

    /// iOSの`CohabitantJoinContent`と同じく、閉じる操作（ナビゲーションバーの閉じるボタン・「あとで」・「はじめる」など）は
    /// どの状態にもある。参加の確認を出しているときだけ「参加する」を押せる。
    /// iOSでは参加の画面を`fullScreenCover`で出すので、下へスワイプして閉じる操作は並べない（ペイウォールと同じ）
    func cohabitantJoinActions(_ host: any CohabitantJoinHosting) -> [AvailableAction] {
        guard let join = host.join else {
            return [
                AvailableAction("openJoin", summary: "招待リンクを開く（グループに参加する画面を出す）") { _ in
                    host.openJoin()
                },
            ]
        }
        return cohabitantJoinActions(join)
    }

    /// 参加の画面の操作。ログイン後のタブの画面から出した参加の画面でも使う
    func cohabitantJoinActions(_ join: CohabitantJoinViewModel) -> [AvailableAction] {
        var actions: [AvailableAction] = []
        if case .confirming = join.state {
            actions.append(AvailableAction("join", summary: "「参加する」を押す") { _ in
                join.send(.joinTapped)
            })
        }
        actions.append(AvailableAction("close", summary: "閉じる（閉じるボタン・「あとで」・参加を終えたあとのボタン）") { _ in
            join.send(.closeTapped)
        })
        return actions
    }

}

@MainActor
public extension AgentSession.Root {

    /// 招待リンクからグループに参加する画面を開く元の画面
    static func cohabitantJoin(_ host: any CohabitantJoinHosting) -> Self {
        Self(
            screen: { $0.cohabitantJoinScreen(host) },
            snapshot: { $0.cohabitantJoinSnapshot(host, actions: $1) },
            actions: { $0.cohabitantJoinActions(host) }
        )
    }

}
