//
//  ReceivedRequestSummary.swift
//  LocalPackage
//

import Foundation

/// 今日の家事のうち、自分がお願いされている未完了の家事（ダッシュボードの「あなたへのお願い」。ADR-0087）
///
/// 今日の家事（家事の日付で判定）だけを対象にする。済ませた・やらないにした家事は、お願いが残っていても数えない。
public struct ReceivedRequestSummary: Equatable, Sendable {

    /// お願いされている家事の名前（お願いされた日時の新しい順）
    public let houseworkTitles: [String]
    /// お願いした人の名前（メンバー一覧の順）。グループを抜けた人は含めない
    public let requesterNames: [String]

    public init(houseworkTitles: [String], requesterNames: [String]) {
        self.houseworkTitles = houseworkTitles
        self.requesterNames = requesterNames
    }

    /// お願いされている件数
    public var count: Int {
        houseworkTitles.count
    }

    /// 「あなたへのお願い」を出すかどうか
    public var shouldShow: Bool {
        !houseworkTitles.isEmpty
    }

}

public extension ReceivedRequestSummary {

    /// - Parameter ownUserId: 見ている本人。メンバー一覧の読み込みを待たずに判定できるよう、ログイン情報から渡す
    static func make(
        storedAllItems: StoredAllHouseworkList,
        members: CohabitantMemberList,
        ownUserId: String,
        now: Date,
        calendar: Calendar
    ) -> Self {
        let today = calendar.startOfDay(for: now)
        let todayItems: [HouseworkItem] = storedAllItems.value
            .filter { calendar.startOfDay(for: $0.metaData.indexedDate.value) == today }
            .flatMap(\.items)
        let requestedItems: [RequestedItem] = todayItems.compactMap { item in
            guard item.state == .incomplete, let request = item.request, request.requesteeId == ownUserId else {
                return nil
            }
            return RequestedItem(title: item.title, id: item.id, request: request)
        }
        let sortedItems = requestedItems.sorted(by: RequestedItem.isNewer)
        let requesterIds = Set(sortedItems.map(\.request.requesterId))

        return .init(
            houseworkTitles: sortedItems.map(\.title),
            requesterNames: members.others.filter { requesterIds.contains($0.id) }.map(\.userName)
        )
    }

}

private extension ReceivedRequestSummary {

    /// 自分がお願いされている家事
    struct RequestedItem {

        let title: String
        let id: String
        let request: HouseworkRequest

        /// お願いされた日時の新しい順。同じ日時ならIDの順
        static func isNewer(_ lhs: Self, _ rhs: Self) -> Bool {
            if lhs.request.requestedAt != rhs.request.requestedAt {
                return lhs.request.requestedAt > rhs.request.requestedAt
            }
            return lhs.id < rhs.id
        }

    }

}
