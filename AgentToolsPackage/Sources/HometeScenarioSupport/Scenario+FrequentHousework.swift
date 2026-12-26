//
//  Scenario+FrequentHousework.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

/// いつもの家事の管理画面のシナリオの、保存先の中身と画面の外から決まる値
public struct FrequentHouseworkSetup: Sendable {

    public var items: [FrequentHouseworkItem]
    public var categories: [FrequentHouseworkCustomCategory]
    /// プレミアムプランを購読中か
    public var isPremium: Bool
    /// テンプレートの曜日の家事（取り込みの候補）
    public var templateDays: [HouseworkTemplateDay]
    /// 最初から数えて、書き込みを失敗させる回数
    public var writeFailures: Int
    /// 最初から数えて、いつもの家事の購読をすぐ終わらせる回数（読み込みの失敗）
    public var listenerFailures: Int

    public init(
        items: [FrequentHouseworkItem] = [],
        categories: [FrequentHouseworkCustomCategory] = [],
        isPremium: Bool = false,
        templateDays: [HouseworkTemplateDay] = [],
        writeFailures: Int = 0,
        listenerFailures: Int = 0
    ) {
        self.items = items
        self.categories = categories
        self.isPremium = isPremium
        self.templateDays = templateDays
        self.writeFailures = writeFailures
        self.listenerFailures = listenerFailures
    }

}

public extension Scenario {

    static let frequentNone = Scenario(
        name: "frequent-none",
        summary: "いつもの家事の管理画面。まだ登録していない。テンプレートに洗濯・掃除・料理がある（無料プラン）",
        root: .frequentHousework(.init(templateDays: frequentTemplateDays))
    )

    static let frequentRegistered = Scenario(
        name: "frequent-registered",
        summary: "いつもの家事の管理画面。洗濯のカテゴリに洗濯・洗濯物をたたむ、カテゴリ「庭」に水やり、「その他」に布団干し（無料プラン）",
        root: .frequentHousework(registeredSetup)
    )

    static let frequentLimit = Scenario(
        name: "frequent-limit",
        summary: "いつもの家事の管理画面。無料プランの上限の10件まで登録している",
        root: .frequentHousework(.init(
            items: (1 ... FrequentHouseworkLimitPolicy.freeLimit).map { number in
                frequentItem("item\(number)", "家事\(number)", 10, categoryId: nil, sortOrder: number - 1)
            },
            templateDays: frequentTemplateDays
        ))
    )

    static let frequentSaveFailsOnce = Scenario(
        name: "frequent-save-fails-once",
        summary: "frequent-registeredと同じ。最初の書き込みだけ失敗する",
        root: .frequentHousework({
            var setup = registeredSetup
            setup.writeFailures = 1
            return setup
        }())
    )

    static let frequentLoadFails = Scenario(
        name: "frequent-load-fails",
        summary: "frequent-registeredと同じ。最初の購読が失敗し、読み込みに失敗した画面から始まる",
        root: .frequentHousework({
            var setup = registeredSetup
            setup.listenerFailures = 1
            return setup
        }())
    )

}

extension Scenario {

    /// いつもの家事の管理画面と、その元になる`FrequentHouseworkStore`を組み立て、
    /// iOSと同じく、Storeの購読（アプリのログイン後に始める）を始めてから画面を出す。
    /// 購読は終わらないので、環境を手放すときに止める（`lifetime`）
    @MainActor
    func makeFrequentHouseworkRoot(
        _ setup: FrequentHouseworkSetup,
        tasks: TaskTracker,
        lifetime: ScenarioLifetime
    ) -> AgentSession.Root {
        .frequentHousework(makeFrequentHouseworkViewModel(
            storage: makeFrequentHouseworkStorage(setup, tasks: tasks, lifetime: lifetime),
            isPremium: setup.isPremium,
            templateDays: setup.templateDays,
            tasks: tasks
        ))
    }

    /// いつもの家事の保存先と`FrequentHouseworkStore`。iOSではタブの画面が持ち、管理画面を閉じても残る。
    /// 購読は終わらないので、環境を手放すときに止める（`lifetime`）
    @MainActor
    func makeFrequentHouseworkStorage(
        _ setup: FrequentHouseworkSetup,
        tasks: TaskTracker,
        lifetime: ScenarioLifetime
    ) -> FrequentHouseworkStorage {
        let backend = FixtureFrequentHouseworkBackend(
            items: setup.items,
            categories: setup.categories,
            writeFailures: setup.writeFailures,
            listenerFailures: setup.listenerFailures
        )
        let ids = FixtureSequentialId()
        let store = FrequentHouseworkStore(
            frequentHouseworkClient: backend.client,
            analyticsClient: .previewValue,
            now: { Self.now },
            idGenerator: { ids.next() }
        )
        tasks.run {
            await store.startObserving(cohabitantId: Self.cohabitantId)
        }
        lifetime.frequentHouseworkBackend = backend
        lifetime.onTearDown {
            await store.stopObserving()
        }
        return FrequentHouseworkStorage(store: store, ids: ids)
    }

    /// いつもの家事の管理画面。設定画面から全画面で出すときは、開くたびに作り、`storage`は設定画面と同じ間使い続ける
    @MainActor
    func makeFrequentHouseworkViewModel(
        storage: FrequentHouseworkStorage,
        isPremium: Bool,
        templateDays: [HouseworkTemplateDay],
        tasks: TaskTracker
    ) -> FrequentHouseworkManagementViewModel {
        FrequentHouseworkManagementViewModel(
            context: .init(cohabitantId: Self.cohabitantId, isPremium: isPremium, templateDays: templateDays),
            store: storage.store,
            makeMemoItemId: { storage.ids.next() },
            tasks: tasks
        )
    }

}

private extension Scenario {

    /// テンプレートの家事。月曜に洗濯・掃除、木曜に料理
    static let frequentTemplateDays: [HouseworkTemplateDay] = [
        .init(dayOfWeek: .monday, items: [
            .init(id: .init(id: "t-laundry"), title: "洗濯", point: 10, updatedAt: now),
            .init(id: .init(id: "t-cleaning"), title: "掃除", point: 20, updatedAt: now),
        ]),
        .init(dayOfWeek: .thursday, items: [
            .init(id: .init(id: "t-cooking"), title: "料理", point: 30, updatedAt: now),
        ]),
    ]

    static let registeredSetup = FrequentHouseworkSetup(
        items: [
            frequentItem("laundry", "洗濯", 10, categoryId: "preset.laundry", sortOrder: 0),
            frequentItem("folding", "洗濯物をたたむ", 20, categoryId: "preset.laundry", sortOrder: 1),
            frequentItem("watering", "水やり", 10, categoryId: "garden", sortOrder: 0),
            frequentItem("futon", "布団干し", 30, categoryId: nil, sortOrder: 0),
        ],
        categories: [.init(id: "garden", name: "庭", sortOrder: 0, createdAt: now)],
        templateDays: frequentTemplateDays
    )

    static func frequentItem(
        _ id: String,
        _ title: String,
        _ point: Int,
        categoryId: String?,
        sortOrder: Int
    ) -> FrequentHouseworkItem {
        .init(
            id: id,
            title: title,
            point: point,
            categoryId: categoryId,
            sortOrder: sortOrder,
            createdAt: now,
            updatedAt: now,
            memo: nil
        )
    }

}

/// 作るいつもの家事・カテゴリ・メモの項目に振るID。シナリオごとに`new-1`から順に振る
///
/// Storeは`@Sendable`な同期のクロージャでIDを作るので、ロックで数える
final class FixtureSequentialId: @unchecked Sendable {

    private let lock = NSLock()
    private var count = 0

    func next() -> String {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        return "new-\(count)"
    }

}

/// いつもの家事の`FrequentHouseworkStore`と、IDの採番
@MainActor
struct FrequentHouseworkStorage {

    let store: FrequentHouseworkStore
    let ids: FixtureSequentialId

}
