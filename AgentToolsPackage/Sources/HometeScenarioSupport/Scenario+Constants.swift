//
//  Scenario+Constants.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

/// どのシナリオでも共通の、操作している本人・グループ・現在日時
public extension Scenario {

    /// 操作している本人
    static let account = Account(id: "own", userName: "たいち", cohabitantId: "fixture-cohabitant")
    /// グループのメンバー（自分とパートナー）
    static let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    /// シナリオの現在日時（2026/1/1 12:00 JST）
    static let now = Date(timeIntervalSince1970: 1_767_236_400)

    /// シナリオの今日（`now`の日の0時）
    static var startOfToday: Date {
        calendar.startOfDay(for: now)
    }

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? .current
        calendar.locale = Locale(identifier: "ja_JP")
        return calendar
    }

}
