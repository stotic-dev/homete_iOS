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
        /// 家事テンプレートの画面
        case houseworkTemplate(HouseworkTemplateViewModel)

    }

    public let root: Root
    public let houseworkListStore: HouseworkListStore
    /// ViewModelが始めた非同期の処理
    public let tasks: TaskTracker

    public init(root: Root, houseworkListStore: HouseworkListStore, tasks: TaskTracker) {
        self.root = root
        self.houseworkListStore = houseworkListStore
        self.tasks = tasks
    }

    /// ViewModelが始めた非同期の処理がすべて終わり、書き込んだ家事がStoreに届くまで待つ
    ///
    /// - Note: `HouseworkListStore`は書き込んだ家事を`HouseworkManager`（actor）の通知から受け取るので、
    ///         処理が終わった後にMainActorの順番を譲って、通知を受け取る処理を先に進める。
    ///         通知の経路にactorの移り先が増えて行動テストが不安定になったら、`yieldCountForStoreUpdates`を増やす
    ///         通知を受けて新しい処理が始まること（テンプレートの監視から始まる読み込み直しなど）もあるので、
    ///         順番を譲った後に追跡中の処理が残っていれば、それも終わるまで待ち直す
    public func settle() async {
        repeat {
            await tasks.waitUntilIdle()
            for _ in 0 ..< Self.yieldCountForStoreUpdates {
                await Task.yield()
            }
        } while tasks.hasPendingWork
    }

}

private extension AgentSession {

    /// 書き込みの後、Storeに通知が届くまでにMainActorの順番を譲る回数
    static let yieldCountForStoreUpdates = 20

}
