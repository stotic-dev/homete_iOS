//
//  Scenario+Item.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

extension Scenario {

    /// シナリオの家事。`today`の日の家事として、登録した順（`createdOrder`）に並べる
    static func item(
        id: String,
        title: String,
        point: Int,
        today: Date,
        createdOrder: Int,
        state: HouseworkState = .incomplete,
        executors: [HouseworkExecutor] = [],
        templateHouseworkItemId: HouseworkTemplateItem.ItemId? = nil,
        request: HouseworkRequest? = nil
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
            createdAt: today.addingTimeInterval(TimeInterval(createdOrder)),
            request: request
        )
    }

}
