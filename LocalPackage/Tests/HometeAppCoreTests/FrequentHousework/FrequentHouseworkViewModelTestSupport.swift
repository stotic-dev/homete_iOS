//
//  FrequentHouseworkViewModelTestSupport.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain

/// いつもの家事のViewModelのテストで使う、保存先の代わり
///
/// 書き込みの失敗を決め、書き込み・削除・始めたリスナーを記録する。リスナーは値を流さない
actor FakeFrequentHouseworkBackend {

    /// 書き込み・削除で投げるエラー。`nil`なら成功する
    private var writeError: (any Error)?
    /// まとめて書いたいつもの家事（書いた回ごと）
    private(set) var upsertedItems: [[FrequentHouseworkItem]] = []
    private(set) var deletedItemIds: [String] = []
    /// まとめて書いたカテゴリ（書いた回ごと）
    private(set) var upsertedCategories: [[FrequentHouseworkCustomCategory]] = []
    private(set) var deletedCategoryIds: [String] = []
    /// 始めたリスナーのキー
    private(set) var startedListenerKeys: [String] = []

    func setWriteError(_ error: (any Error)?) {
        writeError = error
    }

    nonisolated var client: FrequentHouseworkClient {
        FrequentHouseworkClient(
            addItemsSnapshotListener: { key, _ in
                await self.startListener(key)
                return AsyncStream.makeStream().stream
            },
            addCategoriesSnapshotListener: { key, _ in
                await self.startListener(key)
                return AsyncStream.makeStream().stream
            },
            upsertItems: { items, _ in try await self.upsertItems(items) },
            deleteItem: { id, _ in try await self.deleteItem(id) },
            upsertCategories: { categories, _ in try await self.upsertCategories(categories) },
            deleteCategory: { id, _ in try await self.deleteCategory(id) }
        )
    }

}

private extension FakeFrequentHouseworkBackend {

    func startListener(_ key: String) {
        startedListenerKeys.append(key)
    }

    func upsertItems(_ items: [FrequentHouseworkItem]) throws {
        if let writeError { throw writeError }
        upsertedItems.append(items)
    }

    func deleteItem(_ id: String) throws {
        if let writeError { throw writeError }
        deletedItemIds.append(id)
    }

    func upsertCategories(_ categories: [FrequentHouseworkCustomCategory]) throws {
        if let writeError { throw writeError }
        upsertedCategories.append(categories)
    }

    func deleteCategory(_ id: String) throws {
        if let writeError { throw writeError }
        deletedCategoryIds.append(id)
    }

}

// MARK: - 組み立て

let frequentTestCohabitantId = "cohabitant"
let frequentTestNow = Date(timeIntervalSince1970: 1_800_000_000)
let frequentTestCreatedAt = Date(timeIntervalSince1970: 1_700_000_000)

let frequentTestLaundry = FrequentHouseworkItem(
    id: "laundry",
    title: "洗濯",
    point: 10,
    categoryId: "preset.laundry",
    sortOrder: 0,
    createdAt: frequentTestCreatedAt,
    updatedAt: frequentTestCreatedAt,
    memo: nil
)
let frequentTestFolding = FrequentHouseworkItem(
    id: "folding",
    title: "洗濯物をたたむ",
    point: 20,
    categoryId: "preset.laundry",
    sortOrder: 1,
    createdAt: frequentTestCreatedAt,
    updatedAt: frequentTestCreatedAt,
    memo: nil
)
let frequentTestGarden = FrequentHouseworkCustomCategory(
    id: "garden",
    name: "庭",
    sortOrder: 0,
    createdAt: frequentTestCreatedAt
)
let frequentTestCar = FrequentHouseworkCustomCategory(
    id: "car",
    name: "車",
    sortOrder: 1,
    createdAt: frequentTestCreatedAt
)

/// 洗濯・洗濯物をたたむの2件と、カテゴリの庭・車
let frequentTestContext = FrequentHouseworkContext(
    items: [frequentTestLaundry, frequentTestFolding],
    customCategories: [frequentTestGarden, frequentTestCar]
)

/// 上限（無料プランの10件）まで登録してある
let frequentTestFullContext = FrequentHouseworkContext(
    items: (0 ..< FrequentHouseworkLimitPolicy.freeLimit).map { index in
        FrequentHouseworkItem(
            id: "item\(index)",
            title: "家事\(index)",
            point: 10,
            categoryId: nil,
            sortOrder: index,
            createdAt: frequentTestCreatedAt,
            updatedAt: frequentTestCreatedAt,
            memo: nil
        )
    },
    customCategories: []
)

/// 月曜に洗濯・掃除、木曜に料理があるテンプレート
let frequentTestTemplateDays: [HouseworkTemplateDay] = [
    .init(dayOfWeek: .monday, items: [
        .init(id: .init(id: "t-laundry"), title: "洗濯", point: 10, updatedAt: frequentTestCreatedAt),
        .init(id: .init(id: "t-cleaning"), title: "掃除", point: 20, updatedAt: frequentTestCreatedAt),
    ]),
    .init(dayOfWeek: .thursday, items: [
        .init(id: .init(id: "t-cooking"), title: "料理", point: 30, updatedAt: frequentTestCreatedAt),
    ]),
]

@MainActor
func makeFrequentTestStore(
    backend: FakeFrequentHouseworkBackend,
    context: FrequentHouseworkContext = frequentTestContext,
    loadState: ListenerLoadState = .loaded,
    analyticsEvents: TestBox<[AnalyticsEvent]> = .init(value: [])
) -> FrequentHouseworkStore {
    FrequentHouseworkStore(
        frequentHouseworkClient: backend.client,
        analyticsClient: .init(log: { analyticsEvents.value.append($0) }),
        context: context,
        loadState: loadState,
        now: { frequentTestNow },
        idGenerator: { "new-id" }
    )
}
