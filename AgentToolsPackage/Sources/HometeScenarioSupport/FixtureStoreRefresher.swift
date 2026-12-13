//
//  FixtureStoreRefresher.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

/// fixtureの保存先に書いた家事を、Storeへ届ける（リスナーの代わり）
///
/// iOSでは家事のリスナーが届けるが、fixtureにはリスナーが無い。書いた後に一覧を取り直さない操作（メモの保存・別の日へまわす）も
/// 反映されるよう、`AgentSession.settle()`で保存先から取り直す。
/// 書き込みが無ければ取り直さない。競合のシナリオ（`completed-by-partner`など）で、操作する前の古い画面の状態を保つため
@MainActor
final class FixtureStoreRefresher {

    private let backend: FixtureHouseworkBackend
    private let houseworkManager: HouseworkManager
    private let calendar: Calendar
    private let cohabitantId: String
    /// 最後に取り直したときの、保存先の書き込みの回数
    private var refreshedWriteCount = 0

    init(
        backend: FixtureHouseworkBackend,
        houseworkManager: HouseworkManager,
        calendar: Calendar,
        cohabitantId: String
    ) {
        self.backend = backend
        self.houseworkManager = houseworkManager
        self.calendar = calendar
        self.cohabitantId = cohabitantId
    }

    /// 前に取り直してから保存先に書き込みがあれば、保存先の家事を取り直してStoreへ届ける
    func refreshIfWritten() async {
        let writeCount = await backend.writeCount
        guard writeCount != refreshedWriteCount else { return }
        refreshedWriteCount = writeCount
        let dates = await backend.items.map(\.indexedDate.value)
        await houseworkManager.reloadUnobservedDays(dates, cohabitantId: cohabitantId, calendar: calendar)
    }

}
