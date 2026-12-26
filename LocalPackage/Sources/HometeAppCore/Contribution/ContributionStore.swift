//
//  ContributionStore.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/04/27.
//

import Foundation
import HometeDomain
import Observation

@MainActor
@Observable
public final class ContributionStore {

    // MARK: state

    public private(set) var contiribution: HouseworkContribution = .init()
    /// スナップショットリスナーの購読状態
    public private(set) var loadState: ListenerLoadState = .loading

    // MARK: Dependencies

    private let houseworkManager: HouseworkManager
    private let calendar: Calendar

    private let observeKey = UUID().uuidString
    /// 集計を始めた順の番号。後から始めた集計の結果を、先に始めた集計の結果で上書きしないために使う
    private var startedUpdateCount = 0
    /// 反映した集計の番号
    private var appliedUpdateNumber = 0
    /// 最初の反映を待っている処理
    private var loadWaiters: [CheckedContinuation<Void, Never>] = []
    /// 最後に反映した集計のもとにした家事。まだ反映していなければ空（`appliedUpdateNumber`が0）
    private var appliedItems: [HouseworkItem] = []
    /// 集計の反映を待っている処理
    private var updateWaiters: [CheckedContinuation<Void, Never>] = []

    // MARK: initialize

    public init(
        houseworkManager: HouseworkManager = .init(houseworkClient: .previewValue),
        calendar: Calendar = .current
    ) {
        self.houseworkManager = houseworkManager
        self.calendar = calendar

        Task {
            await startObserving()
        }
    }

    /// 指定日まで遡って集計できるように、未取得の家事データを追加でフェッチする
    ///
    /// フェッチした家事を`contiribution`に反映し終えてから戻る。
    /// 呼び出し側（分析画面のViewModel）が、戻った直後の`contiribution`で集計し直せるようにするため
    public func fetchIfNeeded(until targetDate: Date, cohabitantId: String, calendar: Calendar) async {
        await houseworkManager.fetchIfNeeded(
            until: targetDate,
            cohabitantId: cohabitantId,
            calendar: calendar
        )
        await updatePoints(from: houseworkManager.allItems)
    }

    /// 購読した家事を最初に反映する（または購読が失敗する）まで待つ
    ///
    /// 購読は初期化時の`Task`で始まるため、呼び出し側はいつ反映されるかを知れない。
    /// CLI・行動テストが、反映した後の`contiribution`で集計を始められるようにするため
    public func waitUntilLoaded() async {
        guard loadState == .loading else { return }
        await withCheckedContinuation { continuation in
            loadWaiters.append(continuation)
        }
    }

    /// `HouseworkManager`の今の家事で集計し、`contiribution`に反映し終えるまで待つ
    ///
    /// 家事が変わってから集計を反映するまでは、購読の通知とバックグラウンドの集計を挟むため、呼び出し側は終わりを知れない。
    /// CLI・行動テストが、家事を完了にしたあとの貢献度を確かめられるようにするため
    /// - Note: 待っている間に家事がまた変われば、その家事の集計まで待つ
    public func waitUntilUpToDate() async {
        while true {
            let latestItems = await houseworkManager.allItems
            // 確かめてから待ち始めるまでの間に反映が挟まらないよう、間に`await`を置かない
            if appliedUpdateNumber > 0, appliedItems == latestItems {
                return
            }
            await withCheckedContinuation { continuation in
                updateWaiters.append(continuation)
            }
        }
    }

}

// MARK: private

private extension ContributionStore {

    func startObserving() async {
        let stream = await houseworkManager.createObserver(observeKey)
        for await result in stream {
            switch result {
            case let .success(items):
                await updatePoints(from: items)
                loadState = .loaded

            case let .failure(error):
                loadState = .failed(error)
            }
            resumeLoadWaiters()
        }
    }

    func resumeLoadWaiters() {
        let waiters = loadWaiters
        loadWaiters = []
        for waiter in waiters {
            waiter.resume()
        }
    }

    func updatePoints(from items: [HouseworkItem]) async {
        startedUpdateCount += 1
        let updateNumber = startedUpdateCount
        let calendar = calendar
        let contribution = await Task.detached {
            // 貢献度のモデル生成は重い処理なのでバックグラウンドで実行する
            HouseworkContribution.make(by: items, calendar: calendar)
        }.value
        // フェッチ後の反映と購読からの反映が並んで走るため、先に始めた（古い家事の）集計が後から終わっても上書きしない
        guard updateNumber > appliedUpdateNumber else { return }
        appliedUpdateNumber = updateNumber
        contiribution = contribution
        appliedItems = items
        let waiters = updateWaiters
        updateWaiters = []
        for waiter in waiters {
            waiter.resume()
        }
    }

}
