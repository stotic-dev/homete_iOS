//
//  HouseworkQuickActionViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

@MainActor
struct HouseworkQuickActionViewModelTest {

    private let today = Date.previewDate(year: 2026, month: 1, day: 1)
    private let tomorrow = Date.previewDate(year: 2026, month: 1, day: 2)
    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    private let laundry = HouseworkItem.makeForTest(
        id: "laundry",
        indexedDate: .previewDate(year: 2026, month: 1, day: 1),
        title: "洗濯",
        point: 10
    )
    private let tasks = TaskTracker()

    // MARK: - メニュー

    @Test("今日の未完了の家事のメニューには、完了・明日にまわす・やらないを出す")
    func menuActionsForToday() {
        // Arrange

        let viewModel = makeViewModel(storedItems: [laundry])

        // Act

        let actual = viewModel.menuActions(for: .init(originalItem: laundry, isRegistered: true), canAddHelper: false)

        // Assert

        #expect(actual == [.complete, .postponeToTomorrow, .remove])
    }

    @Test("昨日の未完了の家事のメニューには、完了・今日にまわす・やらないを出す")
    func menuActionsForYesterday() {
        // Arrange

        let yesterdayItem = HouseworkItem.makeForTest(
            id: "cleaning",
            indexedDate: .previewDate(year: 2025, month: 12, day: 31),
            title: "掃除"
        )
        let viewModel = makeViewModel(storedItems: [yesterdayItem])

        // Act

        let actual = viewModel.menuActions(
            for: .init(originalItem: yesterdayItem, isRegistered: true),
            canAddHelper: false
        )

        // Assert

        #expect(actual == [.complete, .postponeToToday, .remove])
    }

    // MARK: - その場で書き込む操作

    @Test("「やらない」を選ぶと、やらないの関数を呼ぶ")
    func removeSelected() async {
        // Arrange

        let calls = TestBox<[[HouseworkSkipCommand]]>(value: [])
        let viewModel = makeViewModel(
            storedItems: [laundry],
            commandClient: .init(skip: { commands, _ in calls.value.append(commands) })
        )

        // Act

        viewModel.send(.actionSelected(.remove, item: .init(originalItem: laundry, isRegistered: true)))
        await tasks.waitUntilIdle()

        // Assert

        #expect(calls.value == [[.init(item: laundry, isRegistered: true)]])
        #expect(viewModel.state == .init())
    }

    @Test("書き込みに失敗すると、エラーを出す")
    func removeFails() async {
        // Arrange

        let viewModel = makeViewModel(
            storedItems: [laundry],
            commandClient: .init(skip: { _, _ in throw DomainError.noNetwork })
        )

        // Act

        viewModel.send(.actionSelected(.remove, item: .init(originalItem: laundry, isRegistered: true)))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(error: .noNetwork))
    }

    @Test("オフラインと分かっていれば、やらないの関数を呼ばずに、オフラインのエラーを出す")
    func removeSelectedOffline() async {
        // Arrange

        let calls = TestBox<[[HouseworkSkipCommand]]>(value: [])
        let viewModel = makeViewModel(
            storedItems: [laundry],
            commandClient: .init(skip: { commands, _ in calls.value.append(commands) }),
            networkStatusClient: .init(isOnline: { false })
        )

        // Act

        viewModel.send(.actionSelected(.remove, item: .init(originalItem: laundry, isRegistered: true)))
        await tasks.waitUntilIdle()

        // Assert

        #expect(OfflineResult(calls: calls.value, state: viewModel.state) == .init(
            calls: [],
            state: .init(error: .offline)
        ))
    }

    @Test("シートを出す操作（完了にする）は、このViewModelでは何もしない")
    func completeSelectedIsIgnored() async {
        // Arrange

        let calls = TestBox<[[HouseworkCompletionCommand]]>(value: [])
        let viewModel = makeViewModel(
            storedItems: [laundry],
            commandClient: .init(complete: { commands, _ in
                calls.value.append(commands)
                return []
            })
        )

        // Act

        viewModel.send(.actionSelected(.complete, item: .init(originalItem: laundry, isRegistered: true)))
        await tasks.waitUntilIdle()

        // Assert

        #expect(calls.value == [])
        #expect(viewModel.state == .init())
    }

    // MARK: - まわす

    @Test("明日にまわす先に同じ名前の家事があるときは、まわさずに確認のアラートを出す")
    func postponeNeedsConfirmation() async {
        // Arrange

        let sameTitle = HouseworkItem.makeForTest(
            id: "laundry-tomorrow",
            indexedDate: .previewDate(year: 2026, month: 1, day: 2),
            title: "洗濯"
        )
        let viewModel = makeViewModel(storedItems: [laundry, sameTitle])
        let item = HouseworkBoardItem(originalItem: laundry, isRegistered: true)

        // Act

        viewModel.send(.actionSelected(.postponeToTomorrow, item: item))
        await tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkQuickActionViewModel.State(
            postponeConfirmation: .init(item: item, destination: tomorrow, reason: .sameTitle)
        )
        #expect(viewModel.state == expected)
    }

    @Test("確認のアラートで了承すると、アラートを閉じ、まわす家事を1回書き込む")
    func postponeConfirmed() async {
        // Arrange

        let sameTitle = HouseworkItem.makeForTest(
            id: "laundry-tomorrow",
            indexedDate: .previewDate(year: 2026, month: 1, day: 2),
            title: "洗濯"
        )
        let writeCount = TestBox(value: 0)
        let viewModel = makeViewModel(
            storedItems: [laundry, sameTitle],
            houseworkClient: .init(insertOrUpdateItemsHandler: { _, _, _ in writeCount.value += 1 })
        )
        let item = HouseworkBoardItem(originalItem: laundry, isRegistered: true)
        viewModel.send(.actionSelected(.postponeToTomorrow, item: item))
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.postponeConfirmed(.init(item: item, destination: tomorrow, reason: .sameTitle)))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init())
        #expect(writeCount.value == 1)
    }

    @Test("確認のアラートを閉じると、まわさずにアラートを閉じる")
    func postponeConfirmationDismissed() async {
        // Arrange

        let sameTitle = HouseworkItem.makeForTest(
            id: "laundry-tomorrow",
            indexedDate: .previewDate(year: 2026, month: 1, day: 2),
            title: "洗濯"
        )
        let viewModel = makeViewModel(storedItems: [laundry, sameTitle])
        viewModel.send(.actionSelected(.postponeToTomorrow, item: .init(originalItem: laundry, isRegistered: true)))
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.postponeConfirmationDismissed)

        // Assert

        #expect(viewModel.state == .init())
    }

    @Test("エラーのアラートを閉じると、エラーを消す")
    func errorDismissed() async {
        // Arrange

        let viewModel = makeViewModel(
            storedItems: [laundry],
            commandClient: .init(skip: { _, _ in throw DomainError.noNetwork })
        )
        viewModel.send(.actionSelected(.remove, item: .init(originalItem: laundry, isRegistered: true)))
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.errorDismissed)

        // Assert

        #expect(viewModel.state == .init())
    }

    // MARK: - Helper

    private func makeViewModel(
        storedItems: [HouseworkItem],
        houseworkClient: HouseworkClient = .previewValue,
        commandClient: HouseworkCommandClient = .previewValue,
        networkStatusClient: NetworkStatusClient = .previewValue
    ) -> HouseworkQuickActionViewModel {
        HouseworkQuickActionViewModel(
            context: .init(account: account, now: today, templateContext: .init(metadata: nil, houseworkTemplate: [])),
            step: .board,
            houseworkListStore: HouseworkListStore(
                houseworkClient: houseworkClient,
                houseworkCommandClient: commandClient,
                networkStatusClient: networkStatusClient,
                calendar: .japanese,
                now: { [today] in today },
                items: storedItems.map { DailyHouseworkList(items: [$0], metaData: .init(indexedDate: $0.indexedDate)) }
            ),
            calendar: .japanese,
            tasks: tasks
        )
    }

}

private struct OfflineResult: Equatable {

    let calls: [[HouseworkSkipCommand]]
    let state: HouseworkQuickActionViewModel.State

}
