//
//  ThanksReminderProgress+Make.swift
//  LocalPackage
//

import Foundation

public extension ThanksReminderProgress {

    /// 家事の一覧から、今日（家事の日付）の進み具合を数える
    ///
    /// ありがとうを伝えられる家事の一覧（`ThanksPromptSummary`）と同じ判定で数える。
    /// サーバー（homete_backend）がpush-to-start・更新のpushで入れる件数と同じ定義にする（doc/adr/0073）。
    /// - Parameter ownUserId: 見ている本人
    static func make(
        storedAllItems: StoredAllHouseworkList,
        ownUserId: String,
        now: Date,
        calendar: Calendar
    ) -> Self {
        let thankableItems = ThanksPromptSummary.thankableItems(
            on: [calendar.startOfDay(for: now)],
            storedAllItems: storedAllItems,
            ownUserId: ownUserId,
            calendar: calendar
        )
        return .init(
            totalCount: thankableItems.count,
            remainingCount: thankableItems.count { $0.sentThanks(ownUserId: ownUserId) == nil }
        )
    }

}
