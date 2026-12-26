//
//  HouseworkBoardViewModelFixture.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain

/// 家事ボードのViewModelのテストの組み立て
@MainActor
struct HouseworkBoardViewModelFixture {

    let today = Date.previewDate(year: 2026, month: 1, day: 1)
    let yesterday = Date.previewDate(year: 2025, month: 12, day: 31)
    let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    let tasks = TaskTracker()
    let pendingRouteStore = PendingRouteStore()
    /// 購読の操作を呼んだ順（`start`・`restart`・`focus`）
    let subscriptionCalls = TestBox<[SubscriptionCall]>(value: [])

    enum SubscriptionCall: Equatable {

        case start
        case restart
        case focus(Date)

    }

    /// 今日の未完了の洗濯
    var laundry: HouseworkItem {
        .makeForTest(id: "laundry", indexedDate: today, title: "洗濯", point: 10)
    }

    /// 今日のパートナーが完了にした料理
    var cooking: HouseworkItem {
        .makeForTest(
            id: "cooking",
            indexedDate: today,
            title: "料理",
            point: 30,
            state: .completed,
            executors: [.init(userId: "partner", percentage: 100, point: 30)]
        )
    }

    /// 昨日の未完了の掃除
    var cleaning: HouseworkItem {
        .makeForTest(id: "cleaning", indexedDate: yesterday, title: "掃除", point: 20)
    }

    var templateContext: HouseworkTemplateContext {
        .init(metadata: nil, houseworkTemplate: [])
    }

    func context(storagePolicy: HouseworkStoragePolicy = .premium) -> HouseworkBoardViewModel.Context {
        .init(
            now: today,
            account: account,
            members: members,
            templateContext: templateContext,
            storagePolicy: storagePolicy,
            isTemplateLoading: false
        )
    }

    /// 今日を起点に、`selectedDate`を選んだ日付の一覧
    func dateList(
        selectedDate: Date? = nil,
        storagePolicy: HouseworkStoragePolicy = .premium
    ) -> HouseworkDateList {
        .init(anchorDate: today, selectedDate: selectedDate ?? today, calendar: .japanese, storagePolicy: storagePolicy)
    }

    /// 家事の一覧に洗濯・料理・掃除を入れて作る
    func makeViewModel(
        commandClient: HouseworkCommandClient = .previewValue,
        storagePolicy: HouseworkStoragePolicy = .premium
    ) -> HouseworkBoardViewModel {
        makeViewModel(
            storedItems: [laundry, cooking, cleaning],
            commandClient: commandClient,
            storagePolicy: storagePolicy
        )
    }

    /// - Parameter storedItems: 家事の一覧に入れておく家事
    func makeViewModel(
        storedItems: [HouseworkItem],
        commandClient: HouseworkCommandClient,
        storagePolicy: HouseworkStoragePolicy
    ) -> HouseworkBoardViewModel {
        let byDate = Dictionary(grouping: storedItems) { $0.indexedDate }
        return makeViewModel(
            store: HouseworkListStore(
                houseworkCommandClient: commandClient,
                calendar: .japanese,
                now: { [today] in today },
                items: byDate.keys.sorted { $0.value < $1.value }.map { date in
                    DailyHouseworkList(items: byDate[date] ?? [], metaData: .init(indexedDate: date))
                }
            ),
            storagePolicy: storagePolicy
        )
    }

    func makeViewModel(
        store: HouseworkListStore,
        storagePolicy: HouseworkStoragePolicy = .premium
    ) -> HouseworkBoardViewModel {
        let calls = subscriptionCalls
        return HouseworkBoardViewModel(
            context: context(storagePolicy: storagePolicy),
            houseworkListStore: store,
            pendingRouteStore: pendingRouteStore,
            subscription: .init(
                start: { _ in calls.value.append(.start) },
                restart: { _ in calls.value.append(.restart) },
                focus: { calls.value.append(.focus($0)) }
            ),
            calendar: .japanese,
            makeUUID: { UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID() },
            tasks: tasks
        )
    }

}
