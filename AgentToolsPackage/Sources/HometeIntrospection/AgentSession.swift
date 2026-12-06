//
//  AgentSession.swift
//  AgentToolsPackage
//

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
        /// 家事詳細を開く元の画面
        case houseworkDetail(any HouseworkDetailHosting)

    }

    public let root: Root
    public let houseworkListStore: HouseworkListStore
    /// ViewModelが始めた非同期の処理
    public let tasks: TaskTracker
    /// 保存先に書いた家事を、Storeへ届ける
    ///
    /// iOSでは家事のリスナーが届けるが、CLI・行動テストにはリスナーが無い。書いた後に一覧を取り直さない操作
    /// （メモの保存・別の日へまわす）も反映されるよう、`settle()`で保存先から取り直す
    private let refreshStore: @MainActor () async -> Void

    public init(
        root: Root,
        houseworkListStore: HouseworkListStore,
        tasks: TaskTracker,
        refreshStore: @escaping @MainActor () async -> Void
    ) {
        self.root = root
        self.houseworkListStore = houseworkListStore
        self.tasks = tasks
        self.refreshStore = refreshStore
    }

    /// ViewModelが始めた非同期の処理がすべて終わり、書き込んだ家事がStoreに届くまで待つ
    ///
    /// - Note: `HouseworkListStore`は書き込んだ家事を`HouseworkManager`（actor）の通知から受け取るので、
    ///         処理が終わった後にMainActorの順番を譲って、通知を受け取る処理を先に進める。
    ///         通知の経路にactorの移り先が増えて行動テストが不安定になったら、`yieldCountForStoreUpdates`を増やす
    public func settle() async {
        await tasks.waitUntilIdle()
        await refreshStore()
        for _ in 0 ..< Self.yieldCountForStoreUpdates {
            await Task.yield()
        }
    }

}

private extension AgentSession {

    /// 書き込みの後、Storeに通知が届くまでにMainActorの順番を譲る回数
    static let yieldCountForStoreUpdates = 20

}
