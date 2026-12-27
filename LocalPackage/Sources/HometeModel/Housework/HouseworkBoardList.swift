//
//  HouseworkBoardList.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/09/06.
//

import Foundation

public struct HouseworkBoardList: Equatable, Sendable {

    public private(set) var items: [HouseworkBoardItem]

    public init(
        items: [HouseworkBoardItem]
    ) {
        self.items = items
    }

    public func items(matching state: HouseworkState) -> [HouseworkBoardItem] {
        items.filter { $0.state == state }
    }

}

public extension HouseworkBoardList {

    init(
        dailyList: [DailyHouseworkList],
        selectedDateTemplate: HouseworkTemplateDay?,
        selectedDate: Date,
        calendar: Calendar
    ) {
        let items = dailyList
            .first {
                $0.metaData.indexedDate == .init(value: selectedDate)
            }?.items ?? []

        // テンプレートが存在するときは、条件に合ったテンプレートの家事を未完了で追加する
        guard let selectedDateTemplate else {
            // 別の日へまわしたテンプレートの家事の記録は出さない（テンプレートを消した後も残っているため）
            self.items = items
                .filter { !$0.isPostponedRecord }
                .map { .init(originalItem: $0, isRegistered: true) }
            return
        }

        // テンプレートから出した家事だけを未登録にする。登録済みの家事（お願い・完了などでドキュメントができた
        // テンプレートの家事も含む）を未登録として扱うと、まわすときに同居人が先に登録したものと見なしてまわさない
        let registeredIds = Set(items.map(\.id))
        self.items = selectedDateTemplate.applyTemplate(
            registeredItems: items,
            selectedDate: selectedDate,
            calendar: calendar,
            // 購読の更新で組み立て直しても、メニューなどが持つ未登録の家事のIDが変わらないようにする
            idGenerator: { $0.unregisteredItemId(occurrenceDate: selectedDate, calendar: calendar) }
        )
        .map { .init(originalItem: $0, isRegistered: registeredIds.contains($0.id)) }
    }

}
