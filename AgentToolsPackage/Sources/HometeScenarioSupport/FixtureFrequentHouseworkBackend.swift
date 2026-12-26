//
//  FixtureFrequentHouseworkBackend.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

/// シナリオごとに独立した、いつもの家事とカスタムカテゴリの保存先
///
/// `FrequentHouseworkClient`の境界で、いつもの家事とカスタムカテゴリを手元に持つ。いつもの家事を使う画面
/// （いつもの家事の管理・家事登録の「いつもの家事」）のシナリオが共通に使う。
/// Firestoreと同じく、リスナーは始めたときに今の値を流し、書き込みのたびに新しい値を流す。
/// 書き込みの失敗と、購読がすぐ終わること（リスナーのエラー）を、回数で注入できる。
/// プロセスごと・シナリオごとに作り直すので、起動をまたいで残らない。
public actor FixtureFrequentHouseworkBackend {

    /// 保存されているいつもの家事
    public private(set) var items: [FrequentHouseworkItem]
    /// 保存されているカスタムカテゴリ
    public private(set) var categories: [FrequentHouseworkCustomCategory]

    /// 購読中のリスナーのキー（いつもの家事・カスタムカテゴリ）
    public var listenerKeys: Set<String> {
        Set(itemsContinuations.keys).union(categoriesContinuations.keys)
    }

    /// 書き込み・削除を失敗させる残りの回数
    private var remainingWriteFailures: Int
    /// いつもの家事の購読を、始めてすぐ終わらせる残りの回数
    private var remainingListenerFailures: Int
    private var itemsContinuations: [String: AsyncStream<[FrequentHouseworkItem]>.Continuation] = [:]
    private var categoriesContinuations: [String: AsyncStream<[FrequentHouseworkCustomCategory]>.Continuation] = [:]

    /// - Parameters:
    ///   - items: 保存されているいつもの家事
    ///   - categories: 保存されているカスタムカテゴリ
    ///   - writeFailures: 最初から数えて、書き込み・削除を失敗させる回数（`DomainError.noNetwork`を投げる）
    ///   - listenerFailures: 最初から数えて、いつもの家事の購読を、値を流さずにすぐ終わらせる回数。
    ///     Storeはリスナーが終わると読み込みに失敗したとみなすので、読み込みの失敗と再試行を確かめるのに使う
    public init(
        items: [FrequentHouseworkItem],
        categories: [FrequentHouseworkCustomCategory],
        writeFailures: Int = 0,
        listenerFailures: Int = 0
    ) {
        self.items = items
        self.categories = categories
        remainingWriteFailures = writeFailures
        remainingListenerFailures = listenerFailures
    }

    /// この保存先を使う`FrequentHouseworkClient`
    public nonisolated var client: FrequentHouseworkClient {
        FrequentHouseworkClient(
            addItemsSnapshotListener: { key, _ in await self.addItemsListener(key) },
            addCategoriesSnapshotListener: { key, _ in await self.addCategoriesListener(key) },
            upsertItems: { items, _ in try await self.upsertItems(items) },
            deleteItem: { id, _ in try await self.deleteItem(id) },
            upsertCategories: { categories, _ in try await self.upsertCategories(categories) },
            deleteCategory: { id, _ in try await self.deleteCategory(id) },
            removeListener: { key in await self.removeListener(key) }
        )
    }

}

// MARK: - 書き込み

private extension FixtureFrequentHouseworkBackend {

    func consumeWriteFailure() throws {
        guard remainingWriteFailures > 0 else { return }
        remainingWriteFailures -= 1
        throw DomainError.noNetwork
    }

    func upsertItems(_ written: [FrequentHouseworkItem]) throws {
        try consumeWriteFailure()
        for item in written {
            if let index = items.firstIndex(where: { $0.id == item.id }) {
                items[index] = item
            } else {
                items.append(item)
            }
        }
        itemsContinuations.values.forEach { $0.yield(items) }
    }

    func deleteItem(_ id: String) throws {
        try consumeWriteFailure()
        items.removeAll { $0.id == id }
        itemsContinuations.values.forEach { $0.yield(items) }
    }

    func upsertCategories(_ written: [FrequentHouseworkCustomCategory]) throws {
        try consumeWriteFailure()
        for category in written {
            if let index = categories.firstIndex(where: { $0.id == category.id }) {
                categories[index] = category
            } else {
                categories.append(category)
            }
        }
        categoriesContinuations.values.forEach { $0.yield(categories) }
    }

    /// カテゴリを指している家事は書き換えない（本番と同じく、表示するときに「その他」として扱う）
    func deleteCategory(_ id: String) throws {
        try consumeWriteFailure()
        categories.removeAll { $0.id == id }
        categoriesContinuations.values.forEach { $0.yield(categories) }
    }

}

// MARK: - リスナー

private extension FixtureFrequentHouseworkBackend {

    func addItemsListener(_ key: String) -> AsyncStream<[FrequentHouseworkItem]> {
        let (stream, continuation) = AsyncStream<[FrequentHouseworkItem]>.makeStream()
        if remainingListenerFailures > 0 {
            remainingListenerFailures -= 1
            continuation.finish()
            return stream
        }
        itemsContinuations[key] = continuation
        continuation.yield(items)
        return stream
    }

    func addCategoriesListener(_ key: String) -> AsyncStream<[FrequentHouseworkCustomCategory]> {
        let (stream, continuation) = AsyncStream<[FrequentHouseworkCustomCategory]>.makeStream()
        categoriesContinuations[key] = continuation
        continuation.yield(categories)
        return stream
    }

    func removeListener(_ key: String) {
        itemsContinuations.removeValue(forKey: key)?.finish()
        categoriesContinuations.removeValue(forKey: key)?.finish()
    }

}
