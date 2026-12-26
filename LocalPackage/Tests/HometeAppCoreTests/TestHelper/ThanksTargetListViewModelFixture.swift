//
//  ThanksTargetListViewModelFixture.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain

/// ありがとうの一覧のテストで使う家事とViewModel
///
/// 今日（2026/1/1）に、パートナーが料理（まだ送っていない）と洗濯（ありがとうだけ送った）を終え、自分が掃除を終えている。
/// 昨日には、パートナーが買い物（まだ送っていない）を終えている。
@MainActor
struct ThanksTargetListViewModelFixture {

    let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    /// 2026/1/1 12:00（JST）
    let now = Date(timeIntervalSince1970: 1_767_236_400)
    let tasks = TaskTracker()

    let cooking = HouseworkItem(
        id: "cooking",
        indexedDate: .init(value: Date(timeIntervalSince1970: 1_767_193_200)),
        title: "料理",
        point: 30,
        state: .completed,
        executors: [.solo(userId: "partner", point: 30)],
        effort: .normal,
        executedAt: Date(timeIntervalSince1970: 1_767_229_200),
        templateHouseworkItemId: nil
    )
    let laundry = HouseworkItem(
        id: "laundry",
        indexedDate: .init(value: Date(timeIntervalSince1970: 1_767_193_200)),
        title: "洗濯",
        point: 10,
        state: .completed,
        executors: [.solo(userId: "partner", point: 10)],
        effort: .normal,
        executedAt: Date(timeIntervalSince1970: 1_767_225_600),
        templateHouseworkItemId: nil,
        thanks: ["own": .init(comment: nil, sentAt: Date(timeIntervalSince1970: 1_767_227_400))]
    )
    let cleaning = HouseworkItem(
        id: "cleaning",
        indexedDate: .init(value: Date(timeIntervalSince1970: 1_767_193_200)),
        title: "掃除",
        point: 20,
        state: .completed,
        executors: [.solo(userId: "own", point: 20)],
        effort: .normal,
        executedAt: Date(timeIntervalSince1970: 1_767_222_000),
        templateHouseworkItemId: nil
    )
    /// 昨日（2025/12/31）の買い物
    let shopping = HouseworkItem(
        id: "shopping",
        indexedDate: .init(value: Date(timeIntervalSince1970: 1_767_106_800)),
        title: "買い物",
        point: 15,
        state: .completed,
        executors: [.solo(userId: "partner", point: 15)],
        effort: .normal,
        executedAt: Date(timeIntervalSince1970: 1_767_142_800),
        templateHouseworkItemId: nil
    )

    func makeStore(
        todayItems: [HouseworkItem]? = nil, // swiftlint:disable:this discouraged_optional_collection
        commandClient: HouseworkCommandClient = .init()
    ) -> HouseworkListStore {
        HouseworkListStore(
            houseworkCommandClient: commandClient,
            items: [
                .makeForTest(items: todayItems ?? [cooking, laundry, cleaning]),
                .makeForTest(items: [shopping]),
            ]
        )
    }

    /// - Parameter todayItems: 今日の家事。`nil`なら料理・洗濯・掃除
    func makeTodayViewModel(
        todayItems: [HouseworkItem]? = nil, // swiftlint:disable:this discouraged_optional_collection
        commandClient: HouseworkCommandClient = .init()
    ) -> TodayThanksTargetListViewModel {
        .init(
            context: .init(now: now, members: members, account: account),
            houseworkListStore: makeStore(todayItems: todayItems, commandClient: commandClient),
            calendar: .japanese,
            tasks: tasks
        )
    }

    func makePastViewModel(commandClient: HouseworkCommandClient = .init()) -> PastThanksTargetListViewModel {
        .init(
            context: .init(now: now, members: members, account: account),
            houseworkListStore: makeStore(commandClient: commandClient),
            calendar: .japanese,
            tasks: tasks
        )
    }

    /// 書き込んだありがとうを`written`に積むClient
    func recordingCommandClient(
        _ written: TestBox<[ThanksWrite]>,
        result: HouseworkThanksCommandResult = .recorded
    ) -> HouseworkCommandClient {
        .init(sendThanks: { ids, comment, cohabitantId in
            written.value.append(.init(houseworkIds: ids, comment: comment, cohabitantId: cohabitantId))
            return ids.map { _ in result }
        })
    }

}
