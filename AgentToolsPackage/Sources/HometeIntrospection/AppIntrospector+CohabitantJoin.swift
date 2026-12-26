//
//  AppIntrospector+CohabitantJoin.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

// MARK: - 招待リンクからグループに参加する画面

extension AppIntrospector {

    static let cohabitantJoinActionNames: Set<String> = ["openJoin", "join", "close", "dismiss"]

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
    /// どの状態にもある。参加の確認を出しているときだけ「参加する」を押せ、参加している途中はスワイプで閉じられない
    func cohabitantJoinActions(_ host: any CohabitantJoinHosting) -> [AvailableAction] {
        guard let join = host.join else {
            return [
                AvailableAction("openJoin", summary: "招待リンクを開く（グループに参加する画面を出す）") { _ in
                    host.openJoin()
                },
            ]
        }
        var actions: [AvailableAction] = []
        if case .confirming = join.state {
            actions.append(AvailableAction("join", summary: "「参加する」を押す") { _ in
                join.send(.joinTapped)
            })
        }
        actions.append(AvailableAction("close", summary: "閉じる（閉じるボタン・「あとで」・参加を終えたあとのボタン）") { _ in
            join.send(.closeTapped)
        })
        if join.state != .processing {
            actions.append(AvailableAction("dismiss", summary: "シートを下へスワイプして閉じる") { _ in
                host.dismissJoin()
            })
        }
        return actions
    }

}
