//
//  ThanksTargetSummary.swift
//  LocalPackage
//

import Foundation
import HometeDomain

/// ありがとうを伝えられる家事の一覧（`ThanksTargetListViewModel`）に並べる家事
///
/// 今日の家事（`ThanksPromptSummary`）と過去のありがとう漏れ（`PastThanksPromptSummary`）で、
/// 求め方と並べ方だけが違い、ありがとうの伝え方は同じなので、一覧のViewModelを1つにまとめるために置く。
public protocol ThanksTargetSummary: Equatable, Sendable {

    /// 一覧に並ぶ家事。行・ハートのタップと複数選択の対象になる
    var thankableItems: [HouseworkBoardItem] { get }
    /// まだありがとうを送っていない件数
    var notSentCount: Int { get }

    static func make(storedAllItems: StoredAllHouseworkList, query: ThanksTargetQuery) -> Self

}

/// 一覧に並べる家事を求めるのに使う、家事の一覧以外の値
public struct ThanksTargetQuery: Equatable, Sendable {

    public let members: CohabitantMemberList
    /// 見ている本人
    public let ownUserId: String
    public let now: Date
    public let calendar: Calendar
    /// 一覧を開いた日時
    public let openedAt: Date

    public init(members: CohabitantMemberList, ownUserId: String, now: Date, calendar: Calendar, openedAt: Date) {
        self.members = members
        self.ownUserId = ownUserId
        self.now = now
        self.calendar = calendar
        self.openedAt = openedAt
    }

}

extension ThanksPromptSummary: ThanksTargetSummary {

    /// 今日の家事は、開いた日時に関係なく送った家事も並べる
    public static func make(storedAllItems: StoredAllHouseworkList, query: ThanksTargetQuery) -> Self {
        make(
            storedAllItems: storedAllItems,
            members: query.members,
            ownUserId: query.ownUserId,
            now: query.now,
            calendar: query.calendar
        )
    }

}

extension PastThanksPromptSummary: ThanksTargetSummary {

    public var thankableItems: [HouseworkBoardItem] {
        dailyItems.flatMap(\.items)
    }

    /// 開いてから送った家事は一覧から消さず、送信済みの表示に切り替える（送った直後に行が消えて戸惑わないように）
    public static func make(storedAllItems: StoredAllHouseworkList, query: ThanksTargetQuery) -> Self {
        make(
            storedAllItems: storedAllItems,
            members: query.members,
            ownUserId: query.ownUserId,
            now: query.now,
            calendar: query.calendar,
            keepingSentSince: query.openedAt
        )
    }

}

/// ありがとうを伝えられる今日の家事の一覧
public typealias TodayThanksTargetListViewModel = ThanksTargetListViewModel<ThanksPromptSummary>
/// 過去のありがとう漏れの一覧
public typealias PastThanksTargetListViewModel = ThanksTargetListViewModel<PastThanksPromptSummary>
