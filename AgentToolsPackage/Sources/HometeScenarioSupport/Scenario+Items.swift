//
//  Scenario+Items.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

extension Scenario {

    static func todayItems(today: Date) -> [HouseworkItem] {
        [
            item(id: "laundry", title: "洗濯", point: 10, today: today, createdOrder: 0),
            item(id: "cleaning", title: "掃除", point: 20, today: today, createdOrder: 1),
            item(
                id: "cooking",
                title: "料理",
                point: 30,
                today: today,
                createdOrder: 2,
                state: .completed,
                executors: [.init(userId: "partner", percentage: 100, point: 30)]
            ),
        ]
    }

    /// シナリオの家事。`today`の日の家事として、登録した順（`createdOrder`）に並べる
    static func item(
        id: String,
        title: String,
        point: Int,
        today: Date,
        createdOrder: Int,
        state: HouseworkState = .incomplete,
        executors: [HouseworkExecutor] = [],
        templateHouseworkItemId: HouseworkTemplateItem.ItemId? = nil
    ) -> HouseworkItem {
        HouseworkItem(
            id: id,
            indexedDate: .init(value: today),
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: .normal,
            executedAt: state == .completed ? today : nil,
            templateHouseworkItemId: templateHouseworkItemId,
            // 登録した順に並ぶよう、作った日時をずらす
            createdAt: today.addingTimeInterval(TimeInterval(createdOrder))
        )
    }

}
