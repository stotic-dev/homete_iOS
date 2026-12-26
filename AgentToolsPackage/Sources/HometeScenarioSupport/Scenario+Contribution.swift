//
//  Scenario+Contribution.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let contribution = Scenario(
        name: "contribution",
        summary: "貢献度のサマリーカード。今日・40日前・半年前に記録がある（無料プラン）",
        root: .contribution(isPremium: false),
        items: contributionItems
    )

    static let contributionPremium = Scenario(
        name: "contribution-premium",
        summary: "contributionと同じ。プレミアムプランを購読中",
        root: .contribution(isPremium: true),
        items: contributionItems
    )

}

extension Scenario {

    /// 貢献度のサマリーカードを一番下の画面にする。iOSでカードが出たときと同じく、集計を始めた状態から始める
    @MainActor
    func makeContributionRoot(
        isPremium: Bool,
        houseworkManager: HouseworkManager,
        calendar: Calendar,
        tasks: TaskTracker
    ) -> AgentSession.Root {
        let summary = ContributionSummaryViewModel(
            context: .init(
                now: Self.now,
                members: Self.members,
                account: ownAccount,
                isPremium: isPremium,
                isAdsEnabled: true
            ),
            contributionStore: ContributionStore(houseworkManager: houseworkManager, calendar: calendar),
            analyticsClient: .init(),
            intentDonationClient: .init(),
            calendar: calendar,
            tasks: tasks
        )
        summary.send(.contributionChanged)
        return .contribution(summary, calendar: calendar)
    }

}

private extension Scenario {

    /// 今日に自分とパートナーが1件ずつ、40日前に自分が1件、半年前にパートナーが1件終えた家事
    ///
    /// 40日前の家事は、最初に表示する直近1ヶ月の外で、1つ前の月に入る。起動時のフェッチの外なので、前の月へ戻ると追加でフェッチする
    static func contributionItems(today: Date) -> [HouseworkItem] {
        let calendar = calendar
        let fortyDaysAgo = calendar.date(byAdding: .day, value: -40, to: today) ?? today
        let halfYearAgo = calendar.date(byAdding: .month, value: -6, to: today) ?? today
        return [
            item(
                id: "laundry",
                title: "洗濯",
                point: 10,
                today: today,
                createdOrder: 0,
                state: .completed,
                executors: [.init(userId: "own", percentage: 100, point: 10)]
            ),
            item(
                id: "cooking",
                title: "料理",
                point: 30,
                today: today,
                createdOrder: 1,
                state: .completed,
                executors: [.init(userId: "partner", percentage: 100, point: 30)]
            ),
            item(
                id: "cleaning",
                title: "掃除",
                point: 20,
                today: fortyDaysAgo,
                createdOrder: 2,
                state: .completed,
                executors: [.init(userId: "own", percentage: 100, point: 20)]
            ),
            item(
                id: "shopping",
                title: "買い物",
                point: 15,
                today: halfYearAgo,
                createdOrder: 3,
                state: .completed,
                executors: [.init(userId: "partner", percentage: 100, point: 15)]
            ),
        ]
    }

}
