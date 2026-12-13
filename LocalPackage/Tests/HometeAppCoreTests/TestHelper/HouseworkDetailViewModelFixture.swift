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

    /// - Parameter storedItems: 家事の一覧に入れておく家事
    func makeViewModel(
        item: HouseworkItem,
        storedItems: [HouseworkItem] = [],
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
            onFinish: onFinish
        )
    }

    func makeViewModel(
        item: HouseworkItem,
        store: HouseworkListStore,
        onFinish: @escaping @MainActor (HouseworkDetailViewModel.Outcome) -> Void = { _ in }
    ) -> HouseworkDetailViewModel {
        HouseworkDetailViewModel(
            item: .init(originalItem: item, isRegistered: true),
            context: .init(
                account: account,
                members: members,
                isPremium: false,
                templateContext: .init(metadata: nil, houseworkTemplate: [])
            ),
            houseworkListStore: store,
            makeMemoItemId: { "memo-item" },
            tasks: tasks,
            onFinish: onFinish
        )
    }

}
