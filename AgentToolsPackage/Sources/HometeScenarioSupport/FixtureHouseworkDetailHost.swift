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
/// メモの編集シートで追加するチェックリストの項目のIDは`item-1`から、画像の欄で上げる画像のIDは`image-1`から順に振る。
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
    private var addedMemoItemCount = 0
    private var addedImageCount = 0

    /// - Parameter openingItem: 開く元の画面の行から渡された家事（iOSの`HouseworkDetailLoader`が受け取るもの）。
    ///   `nil`なら、家事の一覧にある`houseworkId`の家事を開く
    public init(
        houseworkId: String,
        openingItem: HouseworkBoardItem?,
        context: HouseworkDetailViewModel.Context,
        houseworkListStore: HouseworkListStore,
        now: Date,
        calendar: Calendar,
        tasks: TaskTracker
    ) {
        self.houseworkId = houseworkId
        self.openingItem = openingItem
        self.context = context
        self.houseworkListStore = houseworkListStore
        self.now = now
        self.calendar = calendar
        self.tasks = tasks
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
            makeMemoItemId: { [weak self] in
                self?.makeMemoItemId() ?? "item"
            },
            makeImageId: { [weak self] in
                self?.makeImageId() ?? "image"
            },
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

    func makeMemoItemId() -> String {
        addedMemoItemCount += 1
        return "item-\(addedMemoItemCount)"
    }

    func makeImageId() -> String {
        addedImageCount += 1
        return "image-\(addedImageCount)"
    }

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
