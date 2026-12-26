//
//  FixtureHouseworkDetailHost.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

/// 家事詳細を開く元の画面の代役
///
/// iOSで今日の家事・家事ボードなどがするのと同じく、家事の一覧にある最新の記録で詳細を開き、
/// 「やらない」にした・別の日へまわしたら詳細を閉じる。閉じた結果は`lastOutcome`に覚える。
/// メモの編集シートで追加するチェックリストの項目のID・画像の欄で上げる画像のIDは、渡されたセッション通しの採番で振る
/// （pushで開くたびに代役を作り直しても、保存済みの項目・画像と同じIDにならない）。
@MainActor
public final class FixtureHouseworkDetailHost: HouseworkDetailHosting {

    public let houseworkId: String
    public let calendar: Calendar
    public private(set) var detail: HouseworkDetailViewModel?
    public private(set) var lastOutcome: HouseworkDetailViewModel.Outcome?
    /// 詳細を閉じたとき（戻るボタン・結果を返した後）に1回だけ呼ぶ。pushで開いた詳細なら、開く元の画面の並びから外す
    public var didClose: (@MainActor () -> Void)?

    private let context: HouseworkDetailViewModel.Context
    /// 開く元の画面の行から渡された家事。未登録のテンプレートの家事は家事の一覧に無いので、これから詳細を作る
    private let openingItem: HouseworkBoardItem?
    private let houseworkListStore: HouseworkListStore
    private let now: Date
    private let tasks: TaskTracker
    private let memoItemIds: ScenarioIdSequence
    private let imageIds: ScenarioIdSequence

    /// - Parameter openingItem: 開く元の画面の行から渡された家事（iOSの`HouseworkDetailLoader`が受け取るもの）。
    ///   `nil`なら、家事の一覧にある`houseworkId`の家事を開く
    public init(
        houseworkId: String,
        openingItem: HouseworkBoardItem?,
        context: HouseworkDetailViewModel.Context,
        houseworkListStore: HouseworkListStore,
        now: Date,
        calendar: Calendar,
        tasks: TaskTracker,
        memoItemIds: ScenarioIdSequence,
        imageIds: ScenarioIdSequence
    ) {
        self.houseworkId = houseworkId
        self.openingItem = openingItem
        self.context = context
        self.houseworkListStore = houseworkListStore
        self.now = now
        self.calendar = calendar
        self.tasks = tasks
        self.memoItemIds = memoItemIds
        self.imageIds = imageIds
    }

    public var storedItem: HouseworkItem? {
        houseworkListStore.items.value.flatMap(\.items).first { $0.id == houseworkId }
    }

    public var postponeDateRange: HouseworkPostponeDateRange? {
        detail.map { detail in
            .init(itemDate: detail.state.item.originalItem.indexedDate.value, now: now, calendar: calendar)
        }
    }

    public func pickedImages(count: Int) -> [@Sendable () async -> Data?] {
        let data = FixtureImageData.png
        return (0 ..< count).map { _ in { data } }
    }

    public func openDetail() {
        guard detail == nil,
              let item = openingItem ?? storedItem.map({ HouseworkBoardItem(originalItem: $0, isRegistered: true) })
        else { return }
        lastOutcome = nil
        detail = HouseworkDetailViewModel(
            item: item,
            context: context,
            houseworkListStore: houseworkListStore,
            makeMemoItemId: { [memoItemIds] in memoItemIds.next() },
            makeImageId: { [imageIds] in imageIds.next() },
            tasks: tasks,
            onFinish: { [weak self] outcome in
                self?.finishedDetail(outcome)
            }
        )
    }

    public func closeDetail() {
        detail?.close()
        detail = nil
        notifyClosed()
    }

}

private extension FixtureHouseworkDetailHost {

    func finishedDetail(_ outcome: HouseworkDetailViewModel.Outcome) {
        // 詳細のViewModelは結果を返したときに自分で閉じている
        detail = nil
        lastOutcome = outcome
        notifyClosed()
    }

    func notifyClosed() {
        let didClose = didClose
        self.didClose = nil
        didClose?()
    }

}
