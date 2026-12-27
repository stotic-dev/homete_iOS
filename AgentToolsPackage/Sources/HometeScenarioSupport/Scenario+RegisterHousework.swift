//
//  Scenario+RegisterHousework.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

/// 家事の登録シートのシナリオの、いつもの家事・入力履歴と画面の外から決まる値
public struct RegisterHouseworkSetup: Sendable {

    /// 保存されているいつもの家事
    public var frequentItems: [FrequentHouseworkItem]
    /// 「新しく入力」で以前に入力した家事
    public var history: [HouseworkEntryHistoryItem]
    /// プレミアムプランを購読中か
    public var isPremium: Bool
    /// 最初から数えて、いつもの家事の書き込みを失敗させる回数
    public var frequentWriteFailures: Int

    public init(
        frequentItems: [FrequentHouseworkItem] = [],
        history: [HouseworkEntryHistoryItem] = [],
        isPremium: Bool = false,
        frequentWriteFailures: Int = 0
    ) {
        self.frequentItems = frequentItems
        self.history = history
        self.isPremium = isPremium
        self.frequentWriteFailures = frequentWriteFailures
    }

}

public extension Scenario {

    static let register = Scenario(
        name: "register",
        summary: "家事の登録シートを開く元の画面。いつもの家事に洗濯・風呂掃除があり、入力履歴にゴミ出し（5pt）がある（無料プラン）",
        root: .registerHousework(registerSetup)
    )

    static let registerFrequentLimit = Scenario(
        name: "register-frequent-limit",
        summary: "家事の登録シートを開く元の画面。無料プランの上限の10件までいつもの家事を登録している",
        root: .registerHousework(.init(
            frequentItems: (1 ... FrequentHouseworkLimitPolicy.freeLimit).map { number in
                registerFrequentItem("item\(number)", "家事\(number)", 10, sortOrder: number - 1)
            }
        ))
    )

    static let registerFailsOnce = Scenario(
        name: "register-fails-once",
        summary: "registerと同じ。最初の家事の書き込みだけ失敗する",
        root: .registerHousework(registerSetup),
        writeFailures: 1
    )

    static let registerFrequentSaveFails = Scenario(
        name: "register-frequent-save-fails",
        summary: "registerと同じ。いつもの家事への書き込みだけ失敗する（家事は登録できる）",
        root: .registerHousework({
            var setup = registerSetup
            setup.frequentWriteFailures = 1
            return setup
        }())
    )

    static let registerPremium = Scenario(
        name: "register-premium",
        summary: "registerと同じ。プレミアムプランで、入力中の家事に画像を添えられる（画像のIDは id-1 から順に振る）",
        root: .registerHousework({
            var setup = registerSetup
            setup.isPremium = true
            return setup
        }())
    )

}

extension Scenario {

    /// 家事の登録シートを開く元の画面と、いつもの家事の`FrequentHouseworkStore`を組み立てる
    ///
    /// iOSと同じく、Storeの購読（アプリのログイン後に始める）を始めておく。購読は終わらないので、環境を手放すときに止める（`lifetime`）
    @MainActor
    func makeRegisterHouseworkRoot(
        _ setup: RegisterHouseworkSetup,
        store houseworkListStore: HouseworkListStore,
        tasks: TaskTracker,
        lifetime: ScenarioLifetime
    ) -> AgentSession.Root {
        let backend = FixtureFrequentHouseworkBackend(
            items: setup.frequentItems,
            categories: [],
            writeFailures: setup.frequentWriteFailures
        )
        let frequentIds = RegisterFrequentId()
        let store = FrequentHouseworkStore(
            frequentHouseworkClient: backend.client,
            analyticsClient: .previewValue,
            now: { Self.now },
            idGenerator: { frequentIds.next() }
        )
        tasks.run {
            await store.startObserving(cohabitantId: Self.cohabitantId)
        }
        lifetime.frequentHouseworkBackend = backend
        lifetime.onTearDown {
            await store.stopObserving()
        }
        let host = FixtureRegisterHouseworkHost(
            dailyHouseworkList: .makeInitialValue(selectedDate: Self.startOfToday, items: [], calendar: Self.calendar),
            isPremium: setup.isPremium,
            houseworkListStore: houseworkListStore,
            frequentHouseworkStore: store,
            houseworkEntryHistoryClient: FixtureHouseworkEntryHistory(.init(items: setup.history)).client,
            tasks: tasks
        )
        return .registerHousework(host)
    }

}

private extension Scenario {

    static let registerSetup = RegisterHouseworkSetup(
        frequentItems: [
            registerFrequentItem("laundry", "洗濯", 10, sortOrder: 0),
            registerFrequentItem("bath", "風呂掃除", 20, sortOrder: 1),
        ],
        history: [.init(title: "ゴミ出し", point: 5)]
    )

    static func registerFrequentItem(
        _ id: String,
        _ title: String,
        _ point: Int,
        sortOrder: Int
    ) -> FrequentHouseworkItem {
        .init(
            id: id,
            title: title,
            point: point,
            categoryId: nil,
            sortOrder: sortOrder,
            createdAt: now,
            updatedAt: now
        )
    }

}

/// いつもの家事に保存した家事に振るID。シナリオごとに`frequent-1`から順に振る
///
/// Storeは`@Sendable`な同期のクロージャでIDを作るので、ロックで数える
private final class RegisterFrequentId: @unchecked Sendable {

    private let lock = NSLock()
    private var count = 0

    func next() -> String {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        return "frequent-\(count)"
    }

}
