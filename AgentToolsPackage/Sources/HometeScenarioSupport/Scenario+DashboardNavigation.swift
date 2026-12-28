//
//  Scenario+DashboardNavigation.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

/// ダッシュボードからpushで開いた画面を確かめるシナリオ（doc/adr/0086）
public extension Scenario {

    static let dashboardManyIncomplete = Scenario(
        name: "dashboard-many-incomplete",
        summary: "ダッシュボード。今日の未完了の家事が5件あり、「もっと表示する」から今日の未完了の家事の一覧を開ける。明日にも洗濯があり、今日の洗濯を明日へまわすと確認のアラートを出す",
        root: .dashboard(.init()),
        items: manyIncompleteItems
    )

    static let dashboardWriteFailsOnce = Scenario(
        name: "dashboard-write-fails-once",
        summary: "dashboardと同じ。最初の書き込みだけ失敗する",
        root: .dashboard(.init(loadsPastHousework: true)),
        writeFailures: 1,
        items: dashboardItems
    )

}

extension Scenario {

    /// 今日の未完了の家事が、ダッシュボードに並べきれない5件と、明日の洗濯
    static func manyIncompleteItems(today: Date) -> [HouseworkItem] {
        [
            item(id: "laundry", title: "洗濯", point: 10, today: today, createdOrder: 0),
            item(id: "cleaning", title: "掃除", point: 20, today: today, createdOrder: 1),
            item(id: "dishes", title: "皿洗い", point: 5, today: today, createdOrder: 2),
            item(id: "trash", title: "ゴミ出し", point: 5, today: today, createdOrder: 3),
            item(id: "bath", title: "風呂掃除", point: 15, today: today, createdOrder: 4),
            item(id: "laundry-tomorrow", title: "洗濯", point: 10, today: day(after: 1, from: today), createdOrder: 0),
        ]
    }

}
