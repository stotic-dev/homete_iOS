//
//  PastIncompleteHouseworkViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct PastIncompleteHouseworkViewModelTest {

    private let today = Date.previewDate(year: 2026, month: 1, day: 2)
    private let yesterday = Date.previewDate(year: 2026, month: 1, day: 1)
    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    private let members = CohabitantMemberList(value: [.init(id: "own", userName: "たいち")], ownId: "own")
    private let tasks = TaskTracker()
    private let pastLaundry = HouseworkItem.makeForTest(
        id: "laundry",
        indexedDate: .previewDate(year: 2026, month: 1, day: 1),
        title: "洗濯",
        point: 10
    )
    private let todayCleaning = HouseworkItem.makeForTest(
        id: "cleaning",
        indexedDate: .previewDate(year: 2026, month: 1, day: 2),
        title: "掃除",
        point: 20
    )

    @Test("昨日以前の未完了の家事を、日ごとに並べる。今日の家事は並べない")
    func listContainsPastIncompleteItems() {
        // Arrange

        let viewModel = makeViewModel(items: [pastLaundry, todayCleaning])

        // Act

        let actual = viewModel.list

        // Assert

        let expected = PastIncompleteHouseworkList(sections: [
            .init(date: yesterday, items: [.init(originalItem: pastLaundry, isRegistered: true)]),
        ])
        #expect(actual == expected)
    }

    @Test("昨日以前の未完了の家事の「完了にする」を押すと、その家事を完了にするシートを開いた直後の状態で出す")
    func completeTappedPresentsCompletion() {
        // Arrange

        let viewModel = makeViewModel(items: [pastLaundry])

        // Act

        viewModel.send(.completeTapped(itemId: "laundry"))

        // Assert

        let expectedItem = HouseworkBoardItem(originalItem: pastLaundry, isRegistered: true)
        let expectedState = HouseworkCompleteViewModel.State(
            allocation: .init(memberIds: ["own"], selectedIds: ["own"], basePoint: 10)
        )
        #expect(viewModel.completion?.item == expectedItem)
        #expect(viewModel.completion?.state == expectedState)
    }

    @Test("一覧に無い家事（今日の家事）では、シートを出さない")
    func completeTappedIgnoresItemNotInList() {
        // Arrange

        let viewModel = makeViewModel(items: [pastLaundry, todayCleaning])

        // Act

        viewModel.send(.completeTapped(itemId: "cleaning"))

        // Assert

        #expect(viewModel.completion == nil)
    }

    @Test("完了にする前に下へスワイプすると、シートを閉じ、シートのViewModelも閉じる")
    func dismissClosesCompletion() {
        // Arrange

        let viewModel = makeViewModel(items: [pastLaundry])
        viewModel.send(.completeTapped(itemId: "laundry"))
        let completion = viewModel.completion

        // Act

        viewModel.send(.completionDismissed)

        // Assert

        #expect(viewModel.completion == nil)
        #expect(completion?.isClosed == true)
    }

    @Test("完了にして演出を見せ終わると、シートを閉じる")
    func praiseFinishedClosesCompletion() async {
        // Arrange

        let viewModel = makeViewModel(items: [pastLaundry])
        viewModel.send(.completeTapped(itemId: "laundry"))
        viewModel.completion?.send(.completeTapped)
        await tasks.waitUntilIdle()

        // Act

        viewModel.completion?.send(.praiseFinished)

        // Assert

        #expect(viewModel.completion == nil)
    }

    @Test("シートを閉じた後に完了が失敗したら、一覧に家事を戻し、出す場所を持つ親へ失敗を伝える")
    func completionFailedAfterClose_reportsToParent() async {
        // Arrange

        let failures = TestBox<[DomainError]>(value: [])
        let viewModel = makeViewModel(
            items: [pastLaundry],
            commandClient: .init(complete: { _, _ in throw DomainError.noNetwork }),
            onCompletionFailed: { failures.value.append($0) }
        )
        viewModel.send(.completeTapped(itemId: "laundry"))
        viewModel.completion?.send(.completeTapped)
        viewModel.completion?.send(.praiseFinished)

        // Act

        await tasks.waitUntilIdle()

        // Assert

        #expect(FailureResult(
            isPresentingCompletion: viewModel.completion != nil,
            listedIds: viewModel.list.sections.flatMap(\.items).map(\.id),
            failures: failures.value
        ) == .init(isPresentingCompletion: false, listedIds: ["laundry"], failures: [.noNetwork]))
    }

    @Test("プレミアムで一覧の末尾が表示されると、さらに前の家事を読み込み始める")
    func endAppearedStartsLoadingOnPremium() async {
        // Arrange

        let viewModel = makeViewModel(items: [pastLaundry], storagePolicy: .premium, olderFetch: .success([]))

        // Act

        viewModel.send(.endAppeared)

        // Assert

        #expect(viewModel.state == .init(olderPeriod: .loading, olderPeriodLoadCount: 0))
        await tasks.waitUntilIdle()
    }

    @Test("さらに前の家事が読み込めると、読み込んだ回数を進め、続けて読み込めるようにする")
    func olderPeriodFetchedCountsUp() async {
        // Arrange

        let older = HouseworkItem.makeForTest(id: "older", indexedDate: .previewDate(year: 2025, month: 11, day: 1))
        let viewModel = makeViewModel(items: [pastLaundry], storagePolicy: .premium, olderFetch: .success([older]))

        // Act

        viewModel.send(.endAppeared)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(olderPeriod: .idle, olderPeriodLoadCount: 1))
    }

    @Test("読み込んだ期間に家事が無ければ、それより前は読み込まない")
    func olderPeriodFetchedNothingReachesEnd() async {
        // Arrange

        let viewModel = makeViewModel(items: [pastLaundry], storagePolicy: .premium, olderFetch: .success([]))

        // Act

        viewModel.send(.endAppeared)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(olderPeriod: .reachedEnd, olderPeriodLoadCount: 0))
    }

    @Test("さらに前の家事の読み込みに失敗すると、次に末尾が表示されたときにやり直せるようにする")
    func olderPeriodFetchFailedReturnsToIdle() async {
        // Arrange

        let viewModel = makeViewModel(items: [pastLaundry], storagePolicy: .premium, olderFetch: .failure(.other))

        // Act

        viewModel.send(.endAppeared)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(olderPeriod: .idle, olderPeriodLoadCount: 0))
    }

    @Test("無料プランでは、一覧の末尾が表示されても読み込まない")
    func endAppearedIgnoredOnFree() async {
        // Arrange

        let fetchCount = TestBox(value: 0)
        let viewModel = makeViewModel(
            items: [pastLaundry],
            storagePolicy: .free,
            olderFetch: .success([]),
            onFetch: { fetchCount.value += 1 }
        )

        // Act

        viewModel.send(.endAppeared)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init())
        #expect(fetchCount.value == 0)
    }

    @Test("プランが変わると、そのプランで読み込むかを決め直す")
    func contextChangedUpdatesContext() {
        // Arrange

        let viewModel = makeViewModel(items: [pastLaundry], storagePolicy: .free)
        let context = PastIncompleteHouseworkViewModel.Context(
            now: today,
            members: members,
            account: account,
            storagePolicy: .premium
        )

        // Act

        viewModel.send(.contextChanged(context))

        // Assert

        #expect(viewModel.context == context)
    }

}

private extension PastIncompleteHouseworkViewModelTest {

    /// - Parameter olderFetch: さらに前の家事を読み込んだときの結果
    func makeViewModel(
        items: [HouseworkItem],
        storagePolicy: HouseworkStoragePolicy = .free,
        olderFetch: Result<[HouseworkItem], DomainError> = .success([]),
        onFetch: (@Sendable () -> Void)? = nil,
        commandClient: HouseworkCommandClient = .previewValue,
        onCompletionFailed: @escaping @MainActor (DomainError) -> Void = { _ in }
    ) -> PastIncompleteHouseworkViewModel {
        let manager = HouseworkManager(
            houseworkClient: .init(fetchItemsHandler: { _, _, _ in
                onFetch?()
                return try olderFetch.get()
            }),
            allItems: items,
            fetchedRange: yesterday ... today
        )
        return PastIncompleteHouseworkViewModel(
            context: .init(now: today, members: members, account: account, storagePolicy: storagePolicy),
            houseworkListStore: HouseworkListStore(
                houseworkCommandClient: commandClient,
                houseworkManager: manager,
                calendar: .japanese,
                items: StoredAllHouseworkList.makeMultiDateList(items: items).value
            ),
            calendar: .japanese,
            tasks: tasks,
            onCompletionFailed: onCompletionFailed
        )
    }

}

private struct FailureResult: Equatable {

    let isPresentingCompletion: Bool
    let listedIds: [String]
    let failures: [DomainError]

}
