//
//  Scenario.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

/// CLI・行動テストの開始時点
public struct Scenario: Sendable {

    /// 一番下に出す画面
    public enum Root: Sendable {

        /// ダッシュボードの「今日の家事」
        case today
        /// 家事メモの編集シートを開く元の画面。編集シートを出した状態から始める
        /// - Parameters:
        ///   - memo: 開く元の画面のメモ。新しく書く場合は`nil`
        ///   - isPremium: プレミアムプランを購読中か
        case memoEdit(memo: HouseworkMemo?, isPremium: Bool)
        /// ダッシュボードの貢献度のサマリーカード
        /// - Parameter isPremium: プレミアムプランを購読中か。閲覧できる期間と広告の表示が変わる
        case contribution(isPremium: Bool)

    }

    public let name: String
    public let summary: String
    private let root: Root
    /// 今日のテンプレート。未登録のテンプレートの家事も「今日の家事」に並ぶ
    private let template: HouseworkTemplateDay?
    private let items: @Sendable (_ today: Date) -> [HouseworkItem]
    /// サーバーに保存されている家事。画面（`items`）より新しい状態から始めるときだけ渡す
    private let serverItems: (@Sendable (_ today: Date) -> [HouseworkItem])?
    private let writeFailures: Int

    public init(
        name: String,
        summary: String,
        root: Root = .today,
        template: HouseworkTemplateDay? = nil,
        writeFailures: Int = 0,
        items: @escaping @Sendable (_ today: Date) -> [HouseworkItem] = { _ in [] },
        serverItems: (@Sendable (_ today: Date) -> [HouseworkItem])? = nil
    ) {
        self.name = name
        self.summary = summary
        self.root = root
        self.template = template
        self.writeFailures = writeFailures
        self.items = items
        self.serverItems = serverItems
    }

    /// 外部依存の失敗を注入するか。注入できるのはfixtureだけ
    var injectsFailures: Bool {
        writeFailures > 0
    }

    /// サーバーに保存されている家事。fixtureの初期値とエミュレーターのシードに使う
    func storedItems(today: Date) -> [HouseworkItem] {
        serverItems?(today) ?? items(today)
    }

    /// このシナリオのfixtureと、それを使う`AgentSession`を作る
    /// - Parameter storage: 端末内の保存先。行動テストはテストごとのメモリ上のDB、CLIは一時ファイルのDBを渡す
    @MainActor
    public func makeEnvironment(storage: ScenarioStorage) -> ScenarioEnvironment {
        let backend = FixtureHouseworkBackend(
            items: storedItems(today: Self.startOfToday),
            now: Self.now,
            callerId: Self.account.id,
            writeFailures: writeFailures
        )
        return makeEnvironment(
            storage: storage,
            clients: .init(houseworkClient: backend.client, houseworkCommandClient: backend.commandClient),
            server: backend
        )
    }

    /// 渡した外部依存（Client）で、このシナリオの`AgentSession`を作る
    ///
    /// エミュレーターに向けるときは、本物のClientと、サーバーに保存された家事の読み方・反映の待ち方を渡す（ADR-0081）。
    /// 画面の初期状態（`items`）はどの向き先でも同じにする。Firestoreの購読（`HouseworkManager.setupObserver`）は
    /// どの向き先でも始めない。サーバーより古い画面から始めるシナリオがあり、購読すると開始時点で画面が変わってしまうため。
    /// サーバー側だけで起きた変化を画面で確かめるシナリオを足すときに、購読と、環境を手放すときの解除を足す。
    /// - Parameters:
    ///   - storage: 端末内の保存先
    ///   - clients: 外部依存のClient
    ///   - server: サーバーに保存されている家事を読む先
    ///   - waitForBackend: 外部依存の書き込みや購読の反映を待つ処理（`AgentSession.settle()`が待つ）
    @MainActor
    public func makeEnvironment(
        storage: ScenarioStorage,
        clients: ScenarioClients,
        server: any ScenarioServer,
        waitForBackend: (@MainActor () async -> Void)? = nil
    ) -> ScenarioEnvironment {
        let calendar = Self.calendar
        let today = Self.startOfToday
        // 起動時のフェッチは今日の分までを終えた状態から始める。それより前の家事は、遡ったときに追加でフェッチする
        let fetchedRange = today ... Self.now
        let fetchedItems = items(today).filter { fetchedRange.contains($0.indexedDate.value) }
        let houseworkManager = HouseworkManager(
            houseworkClient: clients.houseworkClient,
            allItems: fetchedItems,
            fetchedRange: fetchedRange
        )
        let houseworkListStore = HouseworkListStore(
            houseworkClient: clients.houseworkClient,
            houseworkCommandClient: clients.houseworkCommandClient,
            houseworkManager: houseworkManager,
            calendar: calendar,
            now: { Self.now },
            items: StoredAllHouseworkList.makeMultiDateList(items: fetchedItems).value
        )
        let tasks = TaskTracker()
        return ScenarioEnvironment(
            server: server,
            storage: storage,
            session: AgentSession(
                root: makeRoot(
                    houseworkListStore: houseworkListStore,
                    houseworkManager: houseworkManager,
                    calendar: calendar,
                    tasks: tasks
                ),
                houseworkListStore: houseworkListStore,
                tasks: tasks,
                waitForBackend: waitForBackend
            )
        )
    }

}

public extension Scenario {

    /// 操作している本人
    static let account = Account(id: "own", userName: "たいち", cohabitantId: "fixture-cohabitant")
    /// グループのメンバー（自分とパートナー）
    static let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    /// シナリオの現在日時（2026/1/1 12:00 JST）
    static let now = Date(timeIntervalSince1970: 1_767_236_400)

    /// シナリオの今日（`now`の日の0時）
    static var startOfToday: Date {
        calendar.startOfDay(for: now)
    }

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? .current
        calendar.locale = Locale(identifier: "ja_JP")
        return calendar
    }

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

    static let memoNew = Scenario(
        name: "memo-new",
        summary: "メモの編集シート。メモが無い家事に新しく書く（無料プラン）",
        root: .memoEdit(memo: nil, isPremium: false)
    )

    static let memoEdit = Scenario(
        name: "memo-edit",
        summary: "メモの編集シート。書いてあるメモ（テキストと、チェック済みの牛乳・未チェックの卵）を直す（無料プラン）",
        root: .memoEdit(memo: shoppingMemo, isPremium: false)
    )

    static let memoNewPremium = Scenario(
        name: "memo-new-premium",
        summary: "memo-newと同じ。プレミアムプランを購読中",
        root: .memoEdit(memo: nil, isPremium: true)
    )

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

    static let all: [Scenario] = [
        .empty, .today, .completeFailsOnce, .completedByPartner, .templateRegisteredByPartner, .memoNew, .memoEdit,
        .memoNewPremium, .contribution, .contributionPremium,
    ]

    static func named(_ name: String) -> Scenario? {
        all.first { $0.name == name }
    }

}

private extension Scenario {

    static let shoppingMemo = HouseworkMemo(
        text: "駅前のスーパーで",
        checklist: [
            .init(id: "milk", title: "牛乳", isChecked: true),
            .init(id: "egg", title: "卵", isChecked: false),
        ]
    )

    /// 2026/1/1（木）のテンプレート。ゴミ出しが1件
    static let trashTemplate = HouseworkTemplateDay(
        dayOfWeek: .thursday,
        items: [.init(id: .init(id: "trash"), title: "ゴミ出し", point: 5, updatedAt: .distantPast)]
    )

    @MainActor
    func makeRoot(
        houseworkListStore: HouseworkListStore,
        houseworkManager: HouseworkManager,
        calendar: Calendar,
        tasks: TaskTracker
    ) -> AgentSession.Root {
        switch root {
        case .today:
            return .today(TodayHouseworkViewModel(
                context: .init(now: Self.now, template: template, members: Self.members, account: Self.account),
                houseworkListStore: houseworkListStore,
                calendar: calendar,
                tasks: tasks
            ))

        case let .memoEdit(memo, isPremium):
            let host = FixtureMemoEditHost(memo: memo, isPremium: isPremium)
            host.openMemoEdit()
            return .memoEdit(host)

        case let .contribution(isPremium):
            let summary = ContributionSummaryViewModel(
                context: .init(
                    now: Self.now,
                    members: Self.members,
                    account: Self.account,
                    isPremium: isPremium,
                    isAdsEnabled: true
                ),
                contributionStore: ContributionStore(houseworkManager: houseworkManager, calendar: calendar),
                analyticsClient: .init(),
                intentDonationClient: .init(),
                calendar: calendar,
                tasks: tasks
            )
            // iOSでカードが出たときと同じく、集計を始める
            summary.send(.contributionChanged)
            return .contribution(summary, calendar: calendar)
        }
    }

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

/// シナリオの外部依存・端末内の保存先と、それを使う`AgentSession`
public struct ScenarioEnvironment {

    /// サーバーに保存されている家事を読む先（fixtureか、エミュレーター）
    public let server: any ScenarioServer
    /// 端末内の保存先。環境を手放すまで中身を残す
    public let storage: ScenarioStorage
    public let session: AgentSession

}

/// シナリオの`AgentSession`が使う外部依存のClient
public struct ScenarioClients: Sendable {

    public let houseworkClient: HouseworkClient
    public let houseworkCommandClient: HouseworkCommandClient

    public init(houseworkClient: HouseworkClient, houseworkCommandClient: HouseworkCommandClient) {
        self.houseworkClient = houseworkClient
        self.houseworkCommandClient = houseworkCommandClient
    }

}

/// サーバーに保存されている家事を読む先
///
/// 行動テストが、操作の結果としてサーバーに書かれた家事を確かめるのに使う。
/// fixtureは手元に持っている家事を、エミュレーターはサーバーから読んだ家事を返す。
public protocol ScenarioServer: Sendable {

    /// サーバーに保存されている、グループの家事
    func houseworkItems() async throws -> [HouseworkItem]

}

extension FixtureHouseworkBackend: ScenarioServer {

    public func houseworkItems() async throws -> [HouseworkItem] {
        items
    }

}
