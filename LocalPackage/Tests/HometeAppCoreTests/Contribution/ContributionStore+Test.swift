//
//  ContributionStore+Test.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain

extension ContributionStore {

    /// 初回のフェッチを終えた状態から始める`ContributionStore`を作る。購読の直後に`items`が流れる
    /// - Parameters:
    ///   - olderItems: 取得済みより前を追加でフェッチしたときに返す家事
    ///   - onFetch: 追加でフェッチしたときに呼ぶ
    static func makeForTest(
        items: [HouseworkItem],
        fetchedRange: ClosedRange<Date>,
        calendar: Calendar,
        olderItems: [HouseworkItem] = [],
        onFetch: (@Sendable () -> Void)? = nil
    ) -> ContributionStore {
        let manager = HouseworkManager(
            houseworkClient: .init(fetchItemsHandler: { _, _, _ in
                onFetch?()
                return olderItems
            }),
            allItems: items,
            fetchedRange: fetchedRange
        )
        return ContributionStore(houseworkManager: manager, calendar: calendar)
    }

}
