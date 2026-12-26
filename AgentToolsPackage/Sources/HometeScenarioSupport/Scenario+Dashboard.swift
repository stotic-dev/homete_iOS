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
    // swiftlint:disable:next function_parameter_count
    func makeDashboardRoot(
        _ setup: DashboardSetup,
        houseworkListStore: HouseworkListStore,
        houseworkManager: HouseworkManager,
        calendar: Calendar,
        tasks: TaskTracker,
        lifetime: ScenarioLifetime
    ) -> AgentSession.Root {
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
            context: .init(
                now: Self.now,
                template: nil,
                hasTemplate: setup.hasTemplate,
                members: Self.members,
                account: ownAccount,
                isPremium: setup.isPremium,
                isAdsEnabled: true
            ),
            houseworkListStore: houseworkListStore,
            contributionStore: contributionStore,
            cohabitantStore: cohabitantStore,
            // 励ましのカードはまだCLIから見ないので、コメントは生成しない
            encouragementCommentStore: .init(comment: nil),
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
        }
        return .dashboard(dashboard, calendar: calendar)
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

private extension Scenario {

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

}
