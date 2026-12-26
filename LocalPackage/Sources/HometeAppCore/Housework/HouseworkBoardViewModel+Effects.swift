//
//  HouseworkBoardViewModel+Effects.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

// MARK: - 購読

extension HouseworkBoardViewModel {

    /// 家事とメンバーの購読を始める
    /// - Note: ダッシュボードの表示時にも同じ購読を始めている。どちらも購読中なら何もしないため、
    ///         両方のタブを表示しても購読は重複しない。通知から開くとダッシュボードを表示しないまま家事タブに着地するため、こちらでも始める
    func startSubscription() {
        tasks.run { [subscription, context] in
            await subscription.start(context)
        }
    }

    /// 家事の購読をやり直す。リスナーは失敗すると止まるため、張り直して復帰させる
    func restartSubscription() {
        guard !state.isReloading else { return }
        state.isReloading = true
        tasks.run { [subscription, context] in
            await subscription.restart(context)
            self.update(.reloadFinished)
        }
    }

    /// リアルタイムリスナーの期間（前後数日）より前の日を選んだときも、操作や同居人の変更が画面に届くようにする
    func focusSubscription(on date: Date) {
        tasks.run { [subscription] in
            await subscription.focus(date)
        }
    }

    /// 家事の一覧が変わるたびに、選んだ日の家事を組み立て直す
    ///
    /// iOSの`onChange`に頼らず、CLI・行動テストでも同じように組み立て直すため、このViewModelが一覧を見る。
    func observeStoredItems() {
        withObservationTracking {
            _ = houseworkListStore.items
            _ = houseworkListStore.loadState
        } onChange: { [weak self] in
            // 見ている間このViewModelを持ち続けないよう、ここだけは弱参照にする
            guard let self else { return }
            // 変わる直前に呼ばれるので、変わった後の一覧を読めるよう次の順番で組み立てる
            Task { @MainActor in
                self.update(.storedItemsChanged)
                self.observeStoredItems()
            }
        }
    }

}

// MARK: - ありがとう・一括操作

extension HouseworkBoardViewModel {

    /// ハートのタップでは、メッセージを書かずにありがとうだけを伝える（コメントがないので通知は送らない）
    func sendThanks(to item: HouseworkBoardItem) {
        guard let cohabitantId = context.account.cohabitantId else { return }
        let account = context.account
        run { [houseworkListStore] in
            try await houseworkListStore.perform(
                .sendThanks,
                on: item,
                account: account,
                cohabitantId: cohabitantId,
                step: .board
            )
        } finished: {
            .thanksFinished($0)
        }
    }

    func thanksFinished(_ result: Result<Bool, any Error>) {
        switch result {
        case .success(true):
            state.thanksFeedbackCount += 1

        case .success(false):
            break

        case let .failure(error):
            state.error = DomainError.make(error) ?? .other
        }
    }

    /// 一括操作を実行する
    ///
    /// 実行は確定の操作なので、対象を確定したらすぐに選択モードを抜け、書き込みの完了は待たない。
    /// 書き込みはサーバーが受け付けるまで戻らず、通信が遅いと一覧は更新済みなのに選択が残り、オフラインでは抜けられなくなるため。
    /// まとめて書き込むので失敗したときは全件が反映されておらず、エラーを見たユーザーは選び直せばよい。
    func performBulk(_ action: HouseworkQuickAction) {
        guard state.isSelecting, let cohabitantId = context.account.cohabitantId else { return }
        let targets = selection.targets(for: action)
        state.isSelecting = false
        state.selectedIds = []
        let account = context.account
        run { [houseworkListStore] in
            try await houseworkListStore.performBulk(
                action,
                on: targets,
                account: account,
                cohabitantId: cohabitantId,
                step: .board
            )
        } finished: {
            .bulkFinished(action, targets: targets, $0)
        }
    }

    func bulkFinished(
        _ action: HouseworkQuickAction,
        targets: [HouseworkBoardItem],
        _ result: Result<Bool, any Error>
    ) {
        switch result {
        case let .success(hasSentFirstThanks):
            // 何件伝えても演出は1回だけにする
            if hasSentFirstThanks {
                state.thanksFeedbackCount += 1
            }
            if action == .complete {
                state.lastBulkCompletion = .init(
                    completedCount: targets.count,
                    point: targets.reduce(0) { $0 + $1.originalItem.point }
                )
                state.bulkCompletionCount += 1
            }

        case let .failure(error):
            state.error = DomainError.make(error) ?? .other
        }
    }

}

// MARK: - 通知・App Intentから開く画面

extension HouseworkBoardViewModel {

    /// 開く画面を、家事やテンプレートが届くたびに探し直す
    /// - Note: 起動直後は家事がまだ読み込まれていないため、届くまで待つ。完了シートを開く家事は
    ///         テンプレートから出している家事のこともあるため、テンプレートの読み込みも待つ
    func openPendingRoute() {
        openPendingHouseworkDetail()
        openPendingHouseworkComplete()
    }

    /// 通知から開く家事が見つかったら、その家事の詳細画面を開く
    /// - Note: 別の画面を開いていても、通知の家事の詳細だけが積まれた状態にする。
    ///         詳細から戻ったときにその家事が見えるよう、ボードもその家事の日付と状態に切り替える。
    ///         シートや全画面の画面は閉じず、その裏に詳細画面を積む。購入中のペイウォールや入力中の
    ///         シートを通知で勝手に閉じないため
    func openPendingHouseworkDetail() {
        guard let item = pendingRouteStore.takeHouseworkDetailItem(
            in: houseworkListStore.items,
            loadState: houseworkListStore.loadState
        ) else { return }

        state.isSelecting = false
        state.selectedIds = []
        selectDate(item.indexedDate.value)
        if HouseworkState.pageableCases.contains(item.state) {
            state.selectedState = item.state
        }
        state.detailPath = [.init(originalItem: item, isRegistered: true)]
    }

    /// App Intentから完了シートを開く家事が見つかったら、今日の未完了の一覧に切り替えてシートを出す
    /// - Note: 今日の未完了の家事に同じ名前が無ければ（すでに完了していた場合を含む）、家事ボードを開くだけにする。
    ///         同じ名前の家事が複数あるときは、ダッシュボードの未完了の家事と同じ並びの先頭を開く。
    ///         ボードの上に別のシートを出している間は、シートを重ねて出せないため、閉じるまで待つ。
    ///         入力中のシートや購入中のペイウォールを勝手に閉じないよう、こちらからは閉じない
    func openPendingHouseworkComplete() {
        guard !isPresentingModal else { return }
        let isLoading = houseworkListStore.loadState == .loading || context.isTemplateLoading
        let now = context.now
        guard let item = pendingRouteStore.takeHouseworkCompleteItem(isLoading: isLoading, find: { title in
            TodayHouseworkSummary.make(
                storedAllItems: houseworkListStore.items,
                template: context.templateContext.templateOfDay(by: now, calendar: calendar),
                now: now,
                calendar: calendar
            )
            .incompleteItems
            .first { $0.title == title }
        }) else { return }

        state.isSelecting = false
        state.selectedIds = []
        selectDate(now)
        state.selectedState = .incomplete
        state.detailPath = []
        presentCompletion(for: item)
    }

}

private extension HouseworkBoardViewModel {

    /// 非同期の処理を始め、結果を`Message`にして`update(_:)`へ戻す
    func run<Value>(
        _ operation: @escaping @MainActor () async throws -> Value,
        finished: @escaping @MainActor (Result<Value, any Error>) -> Message
    ) {
        tasks.run {
            let result: Result<Value, any Error>
            do {
                result = try await .success(operation())
            } catch {
                result = .failure(error)
            }
            self.update(finished(result))
        }
    }

}
