//
//  Scenario+HouseworkDetail.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let houseworkDetail = Scenario(
        name: "detail",
        summary: "家事詳細。今日の未完了の洗濯（メモ: 洗剤はチェック済み・柔軟剤は未チェック）を開く",
        root: .houseworkDetail(houseworkId: "laundry"),
        items: houseworkDetailItems
    )

    static let houseworkDetailCompleted = Scenario(
        name: "detail-completed",
        summary: "家事詳細。パートナーが今日完了にした料理を開く",
        root: .houseworkDetail(houseworkId: "cooking"),
        items: houseworkDetailItems
    )

    static let houseworkDetailPostponeSameTitle = Scenario(
        name: "detail-postpone-same-title",
        summary: "detailと同じ。明日にも洗濯があり、明日へまわすと確認のアラートを出す",
        root: .houseworkDetail(houseworkId: "laundry"),
        items: { today in
            houseworkDetailItems(today: today) + [
                houseworkDetailItem(
                    id: "laundry-tomorrow",
                    title: "洗濯",
                    point: 10,
                    day: Scenario.calendar.date(byAdding: .day, value: 1, to: today) ?? today
                ),
            ]
        }
    )

}

extension Scenario {

    @MainActor
    static func makeHouseworkDetailRoot(
        houseworkId: String,
        houseworkListStore: HouseworkListStore,
        calendar: Calendar,
        tasks: TaskTracker
    ) -> AgentSession.Root {
        let host = FixtureHouseworkDetailHost(
            houseworkId: houseworkId,
            context: .init(
                account: account,
                members: members,
                isPremium: false,
                templateContext: .init(metadata: nil, houseworkTemplate: [])
            ),
            houseworkListStore: houseworkListStore,
            now: now,
            calendar: calendar,
            tasks: tasks
        )
        host.openDetail()
        return .houseworkDetail(host)
    }

}

private extension Scenario {

    static func houseworkDetailItems(today: Date) -> [HouseworkItem] {
        [
            houseworkDetailItem(
                id: "laundry",
                title: "洗濯",
                point: 10,
                day: today,
                memo: .init(
                    text: "",
                    checklist: [
                        .init(id: "detergent", title: "洗剤", isChecked: true),
                        .init(id: "softener", title: "柔軟剤", isChecked: false),
                    ]
                )
            ),
            houseworkDetailItem(
                id: "cooking",
                title: "料理",
                point: 30,
                day: today,
                state: .completed,
                executors: [.init(userId: "partner", percentage: 100, point: 30)]
            ),
        ]
    }

    static func houseworkDetailItem(
        id: String,
        title: String,
        point: Int,
        day: Date,
        state: HouseworkState = .incomplete,
        executors: [HouseworkExecutor] = [],
        memo: HouseworkMemo? = nil
    ) -> HouseworkItem {
        HouseworkItem(
            id: id,
            indexedDate: .init(value: day),
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: .normal,
            executedAt: state == .completed ? day : nil,
            templateHouseworkItemId: nil,
            createdAt: day,
            memo: memo
        )
    }

}
