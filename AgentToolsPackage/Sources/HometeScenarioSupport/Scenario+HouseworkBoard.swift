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
        root: .houseworkBoard(.init()),
        items: houseworkBoardItems
    )

    static let houseworkBoardPostponeSameTitle = Scenario(
        name: "board-postpone-same-title",
        summary: "boardと同じ。明日にも洗濯があり、今日の洗濯を明日へまわすと確認のアラートを出す",
        root: .houseworkBoard(.init()),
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
        root: .houseworkBoard(.init()),
        writeFailures: 1,
        items: houseworkBoardItems
    )

    static let houseworkBoardCompletedByPartner = Scenario(
        name: "board-completed-by-partner",
        summary: "boardと同じ画面。サーバーでは、洗濯をパートナーが先に完了にしている（画面はまだ未完了のまま。完了にすると関数が弾く）",
        root: .houseworkBoard(.init()),
        items: houseworkBoardItems,
        serverItems: { today in
            houseworkBoardItems(today: today).map { item in
                guard item.id == "laundry" else { return item }
                return item.updateCompleted(
                    at: today,
                    executors: [.init(userId: "partner", percentage: 100, point: item.point)],
                    effort: .normal
                )
            }
        }
    )

    static let houseworkBoardOffline = Scenario(
        name: "board-offline",
        summary: "boardと同じ。端末がオフラインと分かっていて、家事の操作はバックエンドを呼ばずに止まる",
        root: .houseworkBoard(.init()),
        isOffline: true,
        items: houseworkBoardItems
    )

    static let houseworkBoardTemplate = Scenario(
        name: "board-template",
        summary: "boardと同じ。今日の曜日の家事テンプレートに、まだ登録していない風呂掃除がある",
        root: .houseworkBoard(.init(hasTemplate: true)),
        items: houseworkBoardItems
    )

    static let houseworkBoardTemplateRequested = Scenario(
        name: "board-template-requested",
        summary: "board-templateと同じ。今日のテンプレートの風呂掃除は登録済みで、自分がパートナーにお願いしている",
        root: .houseworkBoard(.init(hasTemplate: true)),
        items: { today in
            houseworkBoardItems(today: today) + [
                HouseworkItem(
                    id: "bath-today",
                    indexedDate: .init(value: today),
                    title: "風呂掃除",
                    point: 15,
                    state: .incomplete,
                    executors: [],
                    effort: .normal,
                    executedAt: nil,
                    templateHouseworkItemId: .init(id: "bath"),
                    createdAt: today.addingTimeInterval(2),
                    request: .init(requesteeId: "partner", requesterId: "own", requestedAt: today)
                ),
            ]
        }
    )

    static let incompleteHouseworkList = Scenario(
        name: "incomplete-list",
        summary: "今日の未完了の家事の一覧。todayと同じ家事（洗濯・掃除が未完了）",
        root: .incompleteHouseworkList,
        items: todayItems
    )

}

/// 家事ボードのシナリオの前提
public struct HouseworkBoardSetup: Sendable {

    /// 有料プランか。保存期間（遡って選べる日数）が変わる
    let isPremium: Bool
    /// 今日の曜日に家事テンプレートを置くか
    let hasTemplate: Bool

    init(isPremium: Bool = false, hasTemplate: Bool = false) {
        self.isPremium = isPremium
        self.hasTemplate = hasTemplate
    }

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
        _ setup: HouseworkBoardSetup,
        _ dependencies: ScenarioRootDependencies
    ) -> AgentSession.Root {
        let houseworkListStore = dependencies.houseworkListStore
        let houseworkManager = dependencies.houseworkManager
        let calendar = dependencies.calendar
        let tasks = dependencies.tasks
        let cohabitantId = ownCohabitantId
        let fetch: @MainActor @Sendable (Date) async -> Void = { date in
            await houseworkManager.fetchIfNeeded(until: date, cohabitantId: cohabitantId, calendar: calendar)
        }
        let initialFetchDate = Self.day(after: -Self.initialFetchDays, from: Self.startOfToday)
        let templateContext = Self.templateContext(hasTemplate: setup.hasTemplate, calendar: calendar)
        let board = HouseworkBoardViewModel(
            context: .init(
                now: Self.now,
                account: ownAccount,
                members: Self.members,
                templateContext: templateContext,
                storagePolicy: .init(isPremium: setup.isPremium),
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
            tasks: tasks
        )
        // 購読を始める`.appeared`は、画面が出たときに`AppIntrospector`が送る
        return .houseworkBoard(board, calendar: calendar) { item, pop in
            makePushedHouseworkDetail(
                item,
                isPremium: setup.isPremium,
                templateContext: templateContext,
                dependencies,
                pop: pop
            )
        }
    }

    /// - Parameter openDetail: 家事の行を押して家事詳細をpushする処理。一覧を一番下に出すシナリオでは`nil`
    @MainActor
    func makeIncompleteHouseworkListRoot(
        templateContext: HouseworkTemplateContext,
        _ dependencies: ScenarioRootDependencies,
        openDetail: (@MainActor (HouseworkBoardItem) -> Void)? = nil
    ) -> AgentSession.Root {
        let houseworkListStore = dependencies.houseworkListStore
        let calendar = dependencies.calendar
        let tasks = dependencies.tasks
        return .incompleteHouseworkList(
            IncompleteHouseworkListViewModel(
                context: .init(
                    now: Self.now,
                    account: ownAccount,
                    members: Self.members,
                    templateContext: templateContext
                ),
                houseworkListStore: houseworkListStore,
                calendar: calendar,
                tasks: tasks
            ),
            calendar: calendar,
            openDetail: openDetail
        )
    }

}

extension Scenario {

    /// 家事ボードを開いたときに、今日から遡って取る日数
    static let initialFetchDays = 7

    /// 家事テンプレートを登録しているシナリオで、画面へ渡す家事テンプレート。登録していなければ空
    ///
    /// iOSはアプリ全体で1つの家事テンプレート（Environmentの`houseworkTemplateContext`）を、
    /// 家事ボード・今日の未完了の家事の一覧・家事詳細のどれにも渡す。CLIも同じ値をどの画面にも渡す
    static func templateContext(hasTemplate: Bool, calendar: Calendar) -> HouseworkTemplateContext {
        hasTemplate ? boardTemplateContext(calendar: calendar) : .init(metadata: nil, houseworkTemplate: [])
    }

    /// 今日の曜日に、まだ登録していない風呂掃除（`bath`）を置いた家事テンプレート
    static func boardTemplateContext(calendar: Calendar) -> HouseworkTemplateContext {
        guard let dayOfWeek = DayOfWeek.of(date: startOfToday, calendar: calendar) else {
            return .init(metadata: nil, houseworkTemplate: [])
        }
        let bath = HouseworkTemplateItem(id: .init(id: "bath"), title: "風呂掃除", point: 15, updatedAt: startOfToday)
        return .init(metadata: nil, houseworkTemplate: [.init(dayOfWeek: dayOfWeek, items: [bath])])
    }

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
