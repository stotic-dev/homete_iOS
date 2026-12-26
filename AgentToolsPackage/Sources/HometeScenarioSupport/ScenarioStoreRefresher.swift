//
//  ScenarioStoreRefresher.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

/// サーバーに書いた家事を、Storeへ届ける（リスナーの代わり）
///
/// iOSでは家事のリスナーが届けるが、シナリオの環境はfixtureでもエミュレーターでも購読しない（`Scenario.makeEnvironment`）。
/// 書いた後に一覧を取り直さない操作（メモの保存・別の日へまわす・画像を添える）も反映されるよう、
/// `AgentSession.settle()`でサーバーへの書き込みを待ってから、サーバーの家事を取り直す。
/// サーバーの家事が前に見たときから変わっていなければ取り直さない。競合のシナリオ（`completed-by-partner`など）で、
/// 操作する前の古い画面の状態を保つため
@MainActor
final class ScenarioStoreRefresher {

    private let server: any ScenarioServer
    private let houseworkManager: HouseworkManager
    private let calendar: Calendar
    private let cohabitantId: String
    /// 最後に見たときの、サーバーの家事（IDの順）
    private var lastSeenItems: [HouseworkItem]

    /// - Parameter itemsAtStart: シナリオを始めた時点のサーバーの家事
    init(
        server: any ScenarioServer,
        itemsAtStart: [HouseworkItem],
        houseworkManager: HouseworkManager,
        calendar: Calendar,
        cohabitantId: String
    ) {
        self.server = server
        lastSeenItems = Self.sorted(itemsAtStart)
        self.houseworkManager = houseworkManager
        self.calendar = calendar
        self.cohabitantId = cohabitantId
    }

    /// サーバーへの書き込みを待ち、前に見たときからサーバーの家事が変わっていれば、取り直してStoreへ届ける
    func refreshIfChanged() async {
        await server.waitForSync()
        // 読めなければ取り直さない。書き込みの失敗は、書いた側の処理が受け取る
        guard let items = try? await server.houseworkItems() else { return }
        let sortedItems = Self.sorted(items)
        guard sortedItems != lastSeenItems else { return }
        // iOSのリスナーと同じく、変わった家事の日だけを取り直す。変わっていない日まで取り直すと、
        // 読み込んでいない期間（無料プランで閲覧できる期間より前など）の家事まで一覧に入ってしまう
        let changedDates = sortedItems.filter { !lastSeenItems.contains($0) }.map(\.indexedDate.value)
        lastSeenItems = sortedItems
        await houseworkManager.reloadUnobservedDays(
            changedDates,
            cohabitantId: cohabitantId,
            calendar: calendar
        )
    }

}

private extension ScenarioStoreRefresher {

    /// サーバーが返す順はfixtureとエミュレーターで違うので、IDの順にそろえて比べる
    static func sorted(_ items: [HouseworkItem]) -> [HouseworkItem] {
        items.sorted { $0.id < $1.id }
    }

}
