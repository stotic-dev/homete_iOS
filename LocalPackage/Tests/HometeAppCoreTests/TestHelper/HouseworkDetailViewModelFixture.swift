//
//  HouseworkDetailViewModelFixture.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain

/// 家事詳細のViewModelのテストで使う、決まった依存で組み立てたViewModel
@MainActor
struct HouseworkDetailViewModelFixture {

    let today = Date.previewDate(year: 2026, month: 1, day: 1)
    let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    let tasks = TaskTracker()
    /// 画像の欄で作った画像IDの数。`image-1`から順に振る
    private let imageIdCount = TestBox(value: 0)

    /// - Parameter storedItems: 家事の一覧に入れておく家事
    func makeViewModel(
        item: HouseworkItem,
        storedItems: [HouseworkItem] = [],
        isPremium: Bool = false,
        houseworkClient: HouseworkClient = .previewValue,
        commandClient: HouseworkCommandClient = .previewValue,
        onFinish: @escaping @MainActor (HouseworkDetailViewModel.Outcome) -> Void = { _ in }
    ) -> HouseworkDetailViewModel {
        makeViewModel(
            item: item,
            store: HouseworkListStore(
                houseworkClient: houseworkClient,
                houseworkCommandClient: commandClient,
                calendar: .japanese,
                now: { [today] in today },
                items: storedItems.map { DailyHouseworkList(items: [$0], metaData: .init(indexedDate: $0.indexedDate)) }
            ),
            isPremium: isPremium,
            onFinish: onFinish
        )
    }

    /// - Parameter isRegistered: `false`なら、まだ登録されていない家事（テンプレートから出している家事）として開く
    func makeViewModel(
        item: HouseworkItem,
        store: HouseworkListStore,
        isPremium: Bool = false,
        isRegistered: Bool = true,
        onFinish: @escaping @MainActor (HouseworkDetailViewModel.Outcome) -> Void = { _ in }
    ) -> HouseworkDetailViewModel {
        HouseworkDetailViewModel(
            item: .init(originalItem: item, isRegistered: isRegistered),
            context: .init(
                account: account,
                members: members,
                isPremium: isPremium,
                templateContext: .init(metadata: nil, houseworkTemplate: [])
            ),
            houseworkListStore: store,
            makeMemoItemId: { "memo-item" },
            makeImageId: { [imageIdCount] in
                imageIdCount.value += 1
                return "image-\(imageIdCount.value)"
            },
            tasks: tasks,
            onFinish: onFinish
        )
    }

}
