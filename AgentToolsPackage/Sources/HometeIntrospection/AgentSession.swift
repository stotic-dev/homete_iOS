//
//  AgentSession.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// CLI・行動テストが動かす画面のViewModelと、それが使うStore
///
/// iOSでは`AppTabView`がStoreを組み立て、各画面がViewModelを作る。ここでは同じViewModelを
/// fixtureの依存で組み立てる（`HometeScenarioSupport`の`Scenario`）。
///
/// 一番下の画面はシナリオごとに選ぶ。家事・テンプレート・いつもの家事から開く共通のシートは、
/// 開く元の画面を代役（`MemoEditHosting`）にして動かす。
@MainActor
public final class AgentSession {

    /// 一番下に出している画面
    public enum Root {

        /// ダッシュボードの「今日の家事」
        case today(TodayHouseworkViewModel)
        /// 家事メモの編集シートを開く元の画面
        case memoEdit(any MemoEditHosting)
        /// ダッシュボードの貢献度のサマリーカード。分析画面はここから出す。
        /// ダッシュボード全体はまだViewModelになっていないため、カードを一番下の画面にする（開く元の代役は置かない）
        /// - Parameter calendar: 分析画面の期間を日付で出すのに使う
        case contribution(ContributionSummaryViewModel, calendar: Calendar)

    }

    public let root: Root
    public let houseworkListStore: HouseworkListStore
    /// ViewModelが始めた非同期の処理
    public let tasks: TaskTracker
    /// 外部依存の向き先ごとの、書き込みや購読の反映を待つ処理。fixtureは同期的に反映するので`nil`
    private let waitForBackend: (@MainActor () async -> Void)?

    /// - Parameter waitForBackend: 外部依存の書き込みや購読の反映を待つ処理（エミュレーターに向けるときに渡す）
    public init(
        root: Root,
        houseworkListStore: HouseworkListStore,
        tasks: TaskTracker,
        waitForBackend: (@MainActor () async -> Void)? = nil
    ) {
        self.root = root
        self.houseworkListStore = houseworkListStore
        self.tasks = tasks
        self.waitForBackend = waitForBackend
    }

    /// ViewModelが始めた非同期の処理がすべて終わり、書き込んだ家事がStoreに届くまで待つ
    ///
    /// 外部依存の反映を待つ処理（`waitForBackend`）があれば、それを待ったあと、反映を受けて始まった処理もまた待つ。
    ///
    /// - Note: `HouseworkListStore`は書き込んだ家事を`HouseworkManager`（actor）の通知から受け取るので、
    ///         処理が終わった後にMainActorの順番を譲って、通知を受け取る処理を先に進める。
    ///         通知の経路にactorの移り先が増えて行動テストが不安定になったら、`yieldCountForStoreUpdates`を増やす
    public func settle() async {
        await settleTasks()
        guard let waitForBackend else { return }
        await waitForBackend()
        await settleTasks()
    }

    /// 条件が満たされるまで、`settle()`をくり返して待つ
    ///
    /// 操作のあと、非同期に進む変化（Functionsの呼び出しの結果を画面に反映するなど）を確かめるときに使う。
    /// fixtureでは変化が同期的に起きるので、最初の`settle()`で決まる。
    /// - Note: シナリオの環境はFirestoreを購読しない（`Scenario.makeEnvironment`）。サーバー側だけで起きた変化
    ///         （パートナーの操作やFunctionsが書いたドキュメント）は画面に届かないので、この関数では待てない
    /// - Parameters:
    ///   - timeout: 待つ上限。過ぎたら、条件が満たされていなくても返る
    ///   - condition: 待つ条件
    /// - Returns: 条件が満たされたか
    public func waitUntil(timeout: Duration = .seconds(5), _ condition: () -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while true {
            await settle()
            if condition() {
                return true
            }
            guard clock.now < deadline else {
                return false
            }
            try? await Task.sleep(for: Self.waitUntilInterval)
        }
    }

}

private extension AgentSession {

    func settleTasks() async {
        await tasks.waitUntilIdle()
        for _ in 0 ..< Self.yieldCountForStoreUpdates {
            await Task.yield()
        }
    }

    /// 書き込みの後、Storeに通知が届くまでにMainActorの順番を譲る回数
    static let yieldCountForStoreUpdates = 20

    /// `waitUntil`が条件を確かめ直す間隔
    static let waitUntilInterval = Duration.milliseconds(50)

}
