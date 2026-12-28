//
//  Scenario+ThanksTargetList.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let thanksToday = Scenario(
        name: "thanks-today",
        summary: "ありがとうを伝えられる今日の家事の一覧。パートナーが料理（まだ送っていない）・洗濯（ありがとうだけ送った）を終えている",
        root: .thanksTargetList(isPast: false),
        items: thanksItems
    )

    static let thanksPast = Scenario(
        name: "thanks-past",
        summary: "過去のありがとう漏れの一覧。昨日にパートナーが買い物・ゴミ出し、2日前に風呂掃除を終えている（どれもまだ送っていない）",
        root: .thanksTargetList(isPast: true),
        items: thanksItems
    )

    static let thanksFailsOnce = Scenario(
        name: "thanks-fails-once",
        summary: "thanks-todayと同じ。最初の書き込みだけ失敗する",
        root: .thanksTargetList(isPast: false),
        writeFailures: 1,
        items: thanksItems
    )

}

extension Scenario {

    /// ありがとうの一覧を一番下の画面にする
    ///
    /// 過去の一覧は、iOSで起動時に取得している昨日より前の家事を、開いた時点で取得する（シナリオの起動時のフェッチは今日以降だけのため）
    /// - Parameter openPastList: 今日の一覧から過去の一覧をpushする処理。ダッシュボードから開いたときだけ渡す
    @MainActor
    func makeThanksTargetListRoot(
        _ isPast: Bool,
        store houseworkListStore: HouseworkListStore,
        manager houseworkManager: HouseworkManager,
        tasks: TaskTracker,
        openPastList: (@MainActor () -> Void)? = nil
    ) -> AgentSession.Root {
        let calendar = Self.calendar
        guard isPast else {
            return .thanksTargetList(
                .today(.init(
                    context: .init(now: Self.now, members: Self.members, account: ownAccount),
                    houseworkListStore: houseworkListStore,
                    calendar: calendar,
                    tasks: tasks
                )),
                calendar: calendar,
                openPastList: openPastList
            )
        }
        let pastDay = calendar.date(byAdding: .day, value: -PastThanksPromptSummary.pastDays, to: Self.startOfToday)
        tasks.run { [cohabitantId = ownCohabitantId] in
            await houseworkManager.fetchIfNeeded(
                until: pastDay ?? Self.startOfToday,
                cohabitantId: cohabitantId,
                calendar: calendar
            )
        }
        return .thanksTargetList(
            .past(.init(
                context: .init(now: Self.now, members: Self.members, account: ownAccount),
                houseworkListStore: houseworkListStore,
                calendar: calendar,
                tasks: tasks
            )),
            calendar: calendar
        )
    }

}

private extension Scenario {

    /// 今日・昨日・2日前に、パートナーと自分が終えた家事
    static func thanksItems(today: Date) -> [HouseworkItem] {
        let calendar = calendar
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: today) ?? today
        return [
            completedByPartner(id: "cooking", title: "料理", point: 30, day: today, order: 0),
            // ありがとうだけ送った
            HouseworkItem(
                id: "laundry",
                indexedDate: .init(value: today),
                title: "洗濯",
                point: 10,
                state: .completed,
                executors: [.init(userId: "partner", percentage: 100, point: 10)],
                effort: .normal,
                executedAt: today,
                templateHouseworkItemId: nil,
                thanks: [account.id: .init(comment: nil, sentAt: today)],
                createdAt: today.addingTimeInterval(1)
            ),
            // 自分が終えた家事は並べない
            item(
                id: "cleaning",
                title: "掃除",
                point: 20,
                today: today,
                createdOrder: 2,
                state: .completed,
                executors: [.init(userId: "own", percentage: 100, point: 20)]
            ),
            completedByPartner(id: "shopping", title: "買い物", point: 15, day: yesterday, order: 3),
            completedByPartner(id: "trash", title: "ゴミ出し", point: 5, day: yesterday, order: 4),
            completedByPartner(id: "bath", title: "風呂掃除", point: 20, day: twoDaysAgo, order: 5),
        ]
    }

    /// `day`の日にパートナーが1人で終えた家事
    static func completedByPartner(id: String, title: String, point: Int, day: Date, order: Int) -> HouseworkItem {
        item(
            id: id,
            title: title,
            point: point,
            today: day,
            createdOrder: order,
            state: .completed,
            executors: [.init(userId: "partner", percentage: 100, point: point)]
        )
    }

}
