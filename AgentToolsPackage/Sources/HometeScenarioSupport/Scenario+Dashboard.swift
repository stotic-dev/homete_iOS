//
//  Scenario+Dashboard.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection
import Observation

/// ダッシュボードのシナリオの設定
public struct DashboardSetup: Sendable {

    /// プレミアムプランを購読中か。広告の表示と、やり残している家事をさらに前まで読み込むかが変わる
    public var isPremium: Bool
    /// 家事テンプレートを登録しているか。無ければテンプレートを勧めるバナーが出る
    public var hasTemplate: Bool
    /// 今日より前の家事も読み込んだ状態から始めるか
    ///
    /// iOSは起動時に、プランで閲覧できる期間の家事を読み込む。シナリオの環境は今日以降の家事だけを読み込んだ状態から始めるので
    /// （`Scenario.makeEnvironment`）、やり残している家事を出すシナリオでは、今日より前の3ヶ月分を読み込んでから始める
    public var loadsPastHousework: Bool
    /// 最初から何回、グループの購読を失敗させるか
    public var cohabitantLoadFailures: Int

    public init(
        isPremium: Bool = false,
        hasTemplate: Bool = false,
        loadsPastHousework: Bool = false,
        cohabitantLoadFailures: Int = 0
    ) {
        self.isPremium = isPremium
        self.hasTemplate = hasTemplate
        self.loadsPastHousework = loadsPastHousework
        self.cohabitantLoadFailures = cohabitantLoadFailures
    }

}

public extension Scenario {

    static let dashboard = Scenario(
        name: "dashboard",
        summary: "ダッシュボード。今日の家事が2件（洗濯が未完了・料理が完了済み）と、昨日のやり残し（ゴミ出し）と4ヶ月前のやり残し（窓拭き）を足す（無料プラン・テンプレート無し）",
        root: .dashboard(.init(loadsPastHousework: true)),
        items: dashboardItems
    )

    static let dashboardPremium = Scenario(
        name: "dashboard-premium",
        summary: "dashboardと同じ。プレミアムプランを購読中で、家事テンプレートを登録している",
        root: .dashboard(.init(isPremium: true, hasTemplate: true, loadsPastHousework: true)),
        items: dashboardItems
    )

    static let dashboardRequested = Scenario(
        name: "dashboard-requested",
        summary: "dashboardと同じ家事に、パートナーから自分へお願いされた今日の掃除（未完了）を足す。励ましのカードにあなたへのお願いが出る",
        root: .dashboard(.init(loadsPastHousework: true)),
        items: { today in
            dashboardItems(today: today) + [
                item(
                    id: "cleaning",
                    title: "掃除",
                    point: 20,
                    today: today,
                    createdOrder: 2,
                    request: .init(requesteeId: "own", requesterId: "partner", requestedAt: today)
                ),
            ]
        }
    )

    static let dashboardThanksReceived = Scenario(
        name: "dashboard-thanks-received",
        summary: "ダッシュボード。今日の家事が2件とも完了済み（自分の洗濯にパートナーからありがとうが届いていて、パートナーの料理には自分がありがとうを伝えた）。励ましのカードにねぎらいと、届いたありがとうが出る",
        root: .dashboard(.init()),
        items: thanksReceivedItems
    )

    static let dashboardLoadFailsOnce = Scenario(
        name: "dashboard-load-fails-once",
        summary: "dashboardと同じ。最初のグループの購読だけ失敗する",
        root: .dashboard(.init(loadsPastHousework: true, cohabitantLoadFailures: 1)),
        items: dashboardItems
    )

}

extension Scenario {

    /// ダッシュボードを一番下の画面にする
    ///
    /// iOSでダッシュボードが出たときと同じく、グループを購読し、購読の結果を受けて読み込み中・失敗を組み立てた状態から始める。
    /// 貢献度のサマリーカードは、出たときと同じく集計を始める
    @MainActor
    func makeDashboardRoot(
        _ setup: DashboardSetup,
        _ dependencies: ScenarioRootDependencies
    ) -> AgentSession.Root {
        let houseworkListStore = dependencies.houseworkListStore
        let houseworkManager = dependencies.houseworkManager
        let calendar = dependencies.calendar
        let tasks = dependencies.tasks
        let lifetime = dependencies.lifetime
        let cohabitantId = ownCohabitantId
        let ownId = Self.account.id
        let cohabitantStore = makeDashboardCohabitantStore(setup)
        let contributionStore = ContributionStore(houseworkManager: houseworkManager, calendar: calendar)
        // iOSでは購読の結果が届くと、画面が購読の状態を読み直す。CLIでは結果が届くまで待ってから戻る
        let resubscribe: @MainActor () async -> Void = {
            await cohabitantStore.addSnapshotListenerIfNeeded(cohabitantId, ownId: ownId)
            while cohabitantStore.loadState == .loading {
                await Task.yield()
            }
        }
        let dashboard = DashboardViewModel(
            context: dashboardContext(setup),
            houseworkListStore: houseworkListStore,
            contributionStore: contributionStore,
            cohabitantStore: cohabitantStore,
            encouragementCommentStore: Self.makeEncouragementCommentStore(houseworkManager: houseworkManager),
            // 出した記録は残さず、シナリオを始めるたびにまだ出していない状態から始める
            encouragementDisplayRecordClient: .previewValue,
            analyticsClient: .init(),
            intentDonationClient: .init(),
            calendar: calendar,
            tasks: tasks,
            // シナリオの日付・アカウント・プランは変わらないので、渡された値は使わない
            resubscribe: { _ in await resubscribe() }
        )
        dashboard.contributionSummary.send(.contributionChanged)
        Self.sendContributionChanges(from: contributionStore, to: dashboard.contributionSummary, tasks: tasks)
        // 貢献度の集計はStoreがTaskTrackerの外（バックグラウンド）で進めるため、操作のあと反映し終えるまで待つ。
        // 反映すると、カードへ伝える処理がTaskTrackerに載るので、そのあとの集計し直しはsettleが待てる
        lifetime.onSettle {
            await contributionStore.waitUntilUpToDate()
        }
        Self.refreshEncouragementOnSettle(dashboard.encouragement, lifetime: lifetime)
        tasks.run {
            await resubscribe()
            if setup.loadsPastHousework {
                _ = await houseworkListStore.fetchOlderPeriod(cohabitantId: cohabitantId)
            }
            await contributionStore.waitUntilLoaded()
            while houseworkListStore.loadState == .loading {
                await Task.yield()
            }
            dashboard.send(.loadStateChanged)
            // ホームが出た回として数えるのは、画面が出たときに`AppIntrospector`が送る`.appeared`
            await dashboard.encouragement.updateComment()
        }
        return makeDashboardNavigationRoot(dashboard, setup, dependencies)
    }

    /// ダッシュボードを一番下に出し、pushで開く画面をその上に重ねられるようにする
    @MainActor
    func makeDashboardNavigationRoot(
        _ dashboard: DashboardViewModel,
        _ setup: DashboardSetup,
        _ dependencies: ScenarioRootDependencies
    ) -> AgentSession.Root {
        let navigation = ScreenNavigationPath<DashboardRoute>()
        let pushed = DashboardPushedSetup(
            isPremium: setup.isPremium,
            templateContext: Self.templateContext(hasTemplate: setup.hasTemplate, calendar: dependencies.calendar)
        )
        return .dashboard(
            dashboard,
            calendar: dependencies.calendar,
            navigation: navigation,
            destination: { route, pop in
                makeDashboardDestination(
                    route,
                    pushed,
                    dependencies,
                    push: { navigation.push($0) },
                    pop: pop
                )
            }
        )
    }

    /// ダッシュボードからpushで開く画面。iOSの`RegisteredContent`の`navigationDestination`と同じ画面を、
    /// その画面を一番下に出すシナリオと同じ作り方で作る
    /// - Parameters:
    ///   - push: 開いた画面からさらにpushする（今日の未完了の家事の一覧から家事詳細を開く）
    ///   - pop: 開いた画面が自分で閉じたときに、画面の並びから外す（家事詳細）
    @MainActor
    func makeDashboardDestination(
        _ route: DashboardRoute,
        _ setup: DashboardPushedSetup,
        _ dependencies: ScenarioRootDependencies,
        push: @escaping @MainActor (DashboardRoute) -> Void,
        pop: @escaping @MainActor () -> Void
    ) -> PushedScreen {
        switch route {
        case .incompleteHouseworkList:
            PushedScreen(root: makeIncompleteHouseworkListRoot(templateContext: setup.templateContext, dependencies) {
                push(.houseworkDetail($0))
            })

        case .thanksTargetList, .pastThanksTargetList:
            PushedScreen(
                root: makeThanksTargetListRoot(
                    route == .pastThanksTargetList,
                    store: dependencies.houseworkListStore,
                    manager: dependencies.houseworkManager,
                    tasks: dependencies.tasks,
                    openPastList: { push(.pastThanksTargetList) }
                )
            )

        case let .houseworkDetail(item):
            makePushedHouseworkDetail(
                item,
                isPremium: setup.isPremium,
                templateContext: setup.templateContext,
                dependencies,
                pop: pop
            )
        }
    }

    /// ダッシュボードの表示に使う、画面の外から決まる値。シナリオの日付・アカウントで、広告はアプリ全体で出す設定にする
    private func dashboardContext(_ setup: DashboardSetup) -> DashboardViewModel.Context {
        .init(
            now: Self.now,
            template: nil,
            hasTemplate: setup.hasTemplate,
            members: Self.members,
            account: ownAccount,
            isPremium: setup.isPremium,
            isAdsEnabled: true,
            templateContext: Self.templateContext(hasTemplate: setup.hasTemplate, calendar: Self.calendar)
        )
    }

    /// 決まったグループを届けるfixtureで購読する`CohabitantStore`
    @MainActor
    private func makeDashboardCohabitantStore(_ setup: DashboardSetup) -> CohabitantStore {
        CohabitantStore(
            members: Set(Self.members.value),
            ownId: Self.account.id,
            cohabitantClient: FixtureCohabitantBackend(
                cohabitant: .init(id: ownCohabitantId, members: Self.members.value.map(\.id)),
                loadFailures: setup.cohabitantLoadFailures
            ).client
        )
    }

}

extension Scenario {

    /// 貢献度が変わるたびに、サマリーカードへ伝える
    ///
    /// iOSのカード（`ContributionSummaryComponent`）が、貢献度が変わるたびに集計し直すのと同じにする。
    /// 変わったときに1回だけ呼ばれる監視を、呼ばれるたびに張り直す。Storeを手放せば監視も無くなるので、止める処理は要らない
    /// カードへ伝える処理は`tasks`に載せ、操作のあとの`settle()`が伝え終えるまで待てるようにする
    @MainActor
    static func sendContributionChanges(
        from store: ContributionStore,
        to summary: ContributionSummaryViewModel,
        tasks: TaskTracker
    ) {
        withObservationTracking {
            _ = store.contiribution
        } onChange: {
            // 変わる直前に呼ばれるので、変わった値を読めるようにMainActorの次の順番で伝える
            MainActor.assumeIsolated {
                tasks.run {
                    summary.send(.contributionChanged)
                    sendContributionChanges(from: store, to: summary, tasks: tasks)
                }
            }
        }
    }

    /// 今日の家事が2件（洗濯が未完了、料理が完了済み）と、昨日・4ヶ月前のやり残しが1件ずつ
    ///
    /// 4ヶ月前の家事は、始めるときに読み込む3ヶ月分の外にある。プレミアムで一覧の末尾までスクロールすると読み込む
    static func dashboardItems(today: Date) -> [HouseworkItem] {
        let calendar = calendar
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let fourMonthsAgo = calendar.date(byAdding: .month, value: -4, to: today) ?? today
        return [
            item(id: "laundry", title: "洗濯", point: 10, today: today, createdOrder: 0),
            item(
                id: "cooking",
                title: "料理",
                point: 30,
                today: today,
                createdOrder: 1,
                state: .completed,
                executors: [.init(userId: "partner", percentage: 100, point: 30)]
            ),
            item(id: "trash", title: "ゴミ出し", point: 5, today: yesterday, createdOrder: 0),
            item(id: "window", title: "窓拭き", point: 15, today: fourMonthsAgo, createdOrder: 0),
        ]
    }

    /// 今日の家事が2件とも完了済み。自分の洗濯にパートナーからありがとうが届いていて、パートナーの料理には自分がありがとうを伝えた
    static func thanksReceivedItems(today: Date) -> [HouseworkItem] {
        let thanksSentAt = today.addingTimeInterval(60 * 60 * 9)
        return [
            completedItem(
                id: "laundry",
                title: "洗濯",
                point: 10,
                today: today,
                createdOrder: 0,
                executorId: "own",
                thanks: ["partner": .init(comment: nil, sentAt: thanksSentAt)]
            ),
            completedItem(
                id: "cooking",
                title: "料理",
                point: 30,
                today: today,
                createdOrder: 1,
                executorId: "partner",
                thanks: ["own": .init(comment: nil, sentAt: thanksSentAt)]
            ),
        ]
    }

    /// 1人で終えた、ありがとうのやりとりがある家事。`today`の日の家事として、登録した順（`createdOrder`）に並べる
    static func completedItem( // swiftlint:disable:this function_parameter_count
        id: String,
        title: String,
        point: Int,
        today: Date,
        createdOrder: Int,
        executorId: String,
        thanks: [String: HouseworkThanks]
    ) -> HouseworkItem {
        HouseworkItem(
            id: id,
            indexedDate: .init(value: today),
            title: title,
            point: point,
            state: .completed,
            executors: [.init(userId: executorId, percentage: 100, point: point)],
            effort: .normal,
            executedAt: today,
            templateHouseworkItemId: nil,
            thanks: thanks,
            // 登録した順に並ぶよう、作った日時をずらす
            createdAt: today.addingTimeInterval(TimeInterval(createdOrder))
        )
    }

    /// ねぎらいのコメントを決めるStore。生成は決まった文を返し、保存はしない
    @MainActor
    static func makeEncouragementCommentStore(houseworkManager: HouseworkManager) -> EncouragementCommentStore {
        EncouragementCommentStore(
            houseworkManager: houseworkManager,
            encouragementCommentClient: .init { _ in
                "今日も洗濯、おつかれさまです。こつこつ続けていて、すてきですね"
            },
            cacheClient: .previewValue
        )
    }

    /// 操作のあとの`settle()`で、iOSのカードと同じく、家事が変わっていればねぎらいのコメントを決め直し、出した回を数える
    ///
    /// iOSでは家事・メンバー・日付が変わるとカードの`.task(id:)`が決め直し、出すものが変わると`onChange`が数える
    @MainActor
    static func refreshEncouragementOnSettle(
        _ encouragement: EncouragementCommentViewModel,
        lifetime: ScenarioLifetime
    ) {
        var lastTrigger = encouragement.commentUpdateTrigger
        lifetime.onSettle {
            let trigger = encouragement.commentUpdateTrigger
            if trigger != lastTrigger {
                lastTrigger = trigger
                await encouragement.updateComment()
            }
            encouragement.send(.displayChanged)
        }
    }

}

/// ダッシュボードからpushで開く画面に渡す、シナリオの前提
struct DashboardPushedSetup {

    var isPremium: Bool
    /// iOSのEnvironmentの`houseworkTemplateContext`にあたる、アプリ全体の家事テンプレート
    var templateContext: HouseworkTemplateContext

}
