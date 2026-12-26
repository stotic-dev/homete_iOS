//
//  Scenario+HouseworkBoard.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let houseworkBoard = Scenario(
        name: "board",
        summary: "家事ボード。今日の家事3件（洗濯・掃除が未完了、料理はパートナーが完了）と、昨日の未完了のゴミ出し（無料プラン）",
        root: .houseworkBoard(isPremium: false),
        items: houseworkBoardItems
    )

    static let houseworkBoardPostponeSameTitle = Scenario(
        name: "board-postpone-same-title",
        summary: "boardと同じ。明日にも洗濯があり、今日の洗濯を明日へまわすと確認のアラートを出す",
        root: .houseworkBoard(isPremium: false),
        items: { today in
            houseworkBoardItems(today: today) + [
                item(
                    id: "laundry-tomorrow",
                    title: "洗濯",
                    point: 10,
                    today: day(after: 1, from: today),
                    createdOrder: 0
                ),
            ]
        }
    )

    static let houseworkBoardWriteFailsOnce = Scenario(
        name: "board-write-fails-once",
        summary: "boardと同じ。最初の書き込みだけ失敗する",
        root: .houseworkBoard(isPremium: false),
        writeFailures: 1,
        items: houseworkBoardItems
    )

    static let incompleteHouseworkList = Scenario(
        name: "incomplete-list",
        summary: "今日の未完了の家事の一覧。todayと同じ家事（洗濯・掃除が未完了）",
        root: .incompleteHouseworkList,
        items: todayItems
    )

}

extension Scenario {

    /// 家事ボードを開いた直後の状態で作る
    ///
    /// エミュレーターでは実行ごとにグループが変わるため、本人とグループはこのシナリオの`ownAccount`・`ownCohabitantId`を使う
    ///
    /// iOSの購読（`HouseworkManager.setupObserver`）の代わりに、起動時に遡って取る家事（`initialFetchDays`日前まで）と、
    /// 選んだ日の家事を取るだけにする。リスナーは張らないので、サーバー側だけで起きた変化は届かない（ほかのシナリオと同じ）
    @MainActor
    func makeHouseworkBoardRoot(
        isPremium: Bool,
        houseworkListStore: HouseworkListStore,
        houseworkManager: HouseworkManager,
        calendar: Calendar,
        tasks: TaskTracker
    ) -> AgentSession.Root {
        let cohabitantId = ownCohabitantId
        let fetch: @MainActor @Sendable (Date) async -> Void = { date in
            await houseworkManager.fetchIfNeeded(until: date, cohabitantId: cohabitantId, calendar: calendar)
        }
        let initialFetchDate = Self.day(after: -Self.initialFetchDays, from: Self.startOfToday)
        let board = HouseworkBoardViewModel(
            context: .init(
                now: Self.now,
                account: ownAccount,
                members: Self.members,
                templateContext: .init(metadata: nil, houseworkTemplate: []),
                storagePolicy: .init(isPremium: isPremium),
                isTemplateLoading: false
            ),
            houseworkListStore: houseworkListStore,
            pendingRouteStore: PendingRouteStore(),
            subscription: .init(
                start: { _ in await fetch(initialFetchDate) },
                restart: { _ in await fetch(initialFetchDate) },
                focus: fetch
            ),
            calendar: calendar,
            makeUUID: { Self.boardUUID },
            tasks: tasks
        )
        board.send(.appeared)
        return .houseworkBoard(board, calendar: calendar)
    }

    @MainActor
    func makeIncompleteHouseworkListRoot(
        houseworkListStore: HouseworkListStore,
        calendar: Calendar,
        tasks: TaskTracker
    ) -> AgentSession.Root {
        .incompleteHouseworkList(
            IncompleteHouseworkListViewModel(
                context: .init(
                    now: Self.now,
                    account: ownAccount,
                    members: Self.members,
                    templateContext: .init(metadata: nil, houseworkTemplate: [])
                ),
                houseworkListStore: houseworkListStore,
                calendar: calendar,
                tasks: tasks
            ),
            calendar: calendar
        )
    }

}

private extension Scenario {

    /// 家事ボードを開いたときに、今日から遡って取る日数
    static let initialFetchDays = 7

    /// 未登録のテンプレートの家事に振るID。シナリオにはテンプレートが無いので使われないが、毎回同じ値にする
    static let boardUUID = UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID()

    static func day(after days: Int, from date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    /// 今日の家事3件と、昨日の未完了のゴミ出し
    static func houseworkBoardItems(today: Date) -> [HouseworkItem] {
        todayItems(today: today) + [
            item(id: "trash-yesterday", title: "ゴミ出し", point: 5, today: day(after: -1, from: today), createdOrder: 0),
        ]
    }

}
