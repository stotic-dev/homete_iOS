//
//  Scenario+Today.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let empty = Scenario(name: "empty", summary: "今日の家事が無い")

    static let today = Scenario(
        name: "today",
        summary: "今日の家事が3件（洗濯・掃除が未完了、料理が完了済み）",
        items: todayItems
    )

    static let completeFailsOnce = Scenario(
        name: "complete-fails-once",
        summary: "todayと同じ。最初の書き込みだけ失敗する",
        writeFailures: 1,
        items: todayItems
    )

    static let completedByPartner = Scenario(
        name: "completed-by-partner",
        summary: "todayと同じ画面。サーバーでは、洗濯をパートナーが先に完了にしている（画面はまだ未完了のまま）",
        items: todayItems,
        serverItems: { today in
            todayItems(today: today).map { item in
                guard item.id == "laundry" else { return item }
                return item.updateCompleted(
                    at: today,
                    executors: [.init(userId: "partner", percentage: 100, point: item.point)],
                    effort: .normal
                )
            }
        }
    )

    static let templateRegisteredByPartner = Scenario(
        name: "template-registered-by-partner",
        summary: "todayに、未登録のテンプレートの家事（ゴミ出し）を足した画面。サーバーでは、パートナーが別のIDで同じゴミ出しを登録して完了にしている",
        template: trashTemplate,
        items: todayItems,
        serverItems: { today in
            todayItems(today: today) + [
                item(
                    id: "partner-trash",
                    title: "ゴミ出し",
                    point: 5,
                    today: today,
                    createdOrder: 3,
                    state: .completed,
                    executors: [.init(userId: "partner", percentage: 100, point: 5)],
                    templateHouseworkItemId: trashTemplate.items[0].id
                ),
            ]
        }
    )

}

extension Scenario {

    @MainActor
    func makeTodayRoot(_ dependencies: ScenarioRootDependencies) -> AgentSession.Root {
        // iOSと同じく、完了にするシートを閉じた後の失敗は、ダッシュボードの行のクイックアクションのアラートで出す
        let quickActions = HouseworkQuickActionViewModel(
            context: .init(
                account: ownAccount,
                now: Self.now,
                templateContext: .init(metadata: nil, houseworkTemplate: [])
            ),
            step: .dashboard,
            houseworkListStore: dependencies.houseworkListStore,
            calendar: dependencies.calendar,
            tasks: dependencies.tasks
        )
        let today = TodayHouseworkViewModel(
            context: .init(now: Self.now, template: template, members: Self.members, account: ownAccount),
            houseworkListStore: dependencies.houseworkListStore,
            calendar: dependencies.calendar,
            tasks: dependencies.tasks,
            onCompletionFailed: { quickActions.send(.completionFailed($0)) }
        )
        return .today(today, quickActions: quickActions)
    }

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

}

private extension Scenario {

    /// 2026/1/1（木）のテンプレート。ゴミ出しが1件
    static let trashTemplate = HouseworkTemplateDay(
        dayOfWeek: .thursday,
        items: [.init(id: .init(id: "trash"), title: "ゴミ出し", point: 5, updatedAt: .distantPast)]
    )

}
