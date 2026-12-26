//
//  HouseworkBoardViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

enum HouseworkBoardViewModelTest {

    @MainActor struct BoardCase {}
    @MainActor struct SelectionCase {}
    @MainActor struct SubscriptionCase {}

}

// MARK: - 日付・タブ

extension HouseworkBoardViewModelTest.BoardCase {

    @Test("開くと、今日を選び、今日の家事を並べる")
    func initialState() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()

        // Act

        let viewModel = fixture.makeViewModel()

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList()))
        let expectedItems: [HouseworkBoardItem] = [
            .init(originalItem: fixture.laundry, isRegistered: true),
            .init(originalItem: fixture.cooking, isRegistered: true),
        ]
        #expect(viewModel.boardList == .init(items: expectedItems))
    }

    @Test("日を選ぶと、その日の家事を並べ直し、その日まで購読する期間を寄せる")
    func dateSelected() async {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.dateSelected(fixture.yesterday))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList(selectedDate: fixture.yesterday)))
        #expect(viewModel.boardList == .init(items: [.init(originalItem: fixture.cleaning, isRegistered: true)]))
        #expect(fixture.subscriptionCalls.value == [.focus(fixture.yesterday)])
    }

    @Test("タブを切り替えると、選択モードを抜けて選んでいた家事を外す")
    func stateSelectedExitsSelecting() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()
        viewModel.send(.selectingChanged(true))
        viewModel.send(.selectionChanged(["laundry"]))

        // Act

        viewModel.send(.stateSelected(.completed))

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList(), selectedState: .completed))
    }

    @Test("プランが変わると、選べる日の範囲を組み直す")
    func storagePolicyChanged() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.contextChanged(fixture.context(storagePolicy: .free)))

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList(storagePolicy: .free)))
    }

    @Test("無料プランに変わって選んでいた日が選べなくなると、選べる最も古い日に寄せ、その日まで購読する期間を寄せる")
    func storagePolicyChangedClampsSelectedDate() async {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()
        let longAgo = Date.previewDate(year: 2025, month: 11, day: 1)
        viewModel.send(.dateSelected(longAgo))
        await fixture.tasks.waitUntilIdle()

        // Act

        viewModel.send(.contextChanged(fixture.context(storagePolicy: .free)))
        await fixture.tasks.waitUntilIdle()

        // Assert

        // 無料プランで選べるのは今日（2026年1月1日）から30日前まで
        let oldestSelectableDate = Date.previewDate(year: 2025, month: 12, day: 2)
        let expectedDateList = fixture.dateList(selectedDate: oldestSelectableDate, storagePolicy: .free)
        #expect(viewModel.state == .init(dateList: expectedDateList))
        #expect(fixture.subscriptionCalls.value == [.focus(longAgo), .focus(oldestSelectableDate)])
    }

    @Test("家事の一覧が変わると、選んだ日の家事を並べ直す")
    func storedItemsChanged() async {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let (stream, continuation) = AsyncThrowingStream<[HouseworkItem], Error>.makeStream()
        let manager = HouseworkManager(houseworkClient: .init(
            snapshotListenerHandler: { _, _, _, _ in stream },
            fetchItemsHandler: { _, _, _ in [] }
        ))
        let viewModel = fixture.makeViewModel(store: HouseworkListStore(houseworkManager: manager))
        await manager.setupObserver(
            currentTime: fixture.today,
            cohabitantId: "cohabitant",
            calendar: .japanese,
            storagePolicy: .premium
        )

        // Act

        continuation.yield([fixture.laundry])

        // Assert

        let expected = HouseworkBoardList(items: [.init(originalItem: fixture.laundry, isRegistered: true)])
        for _ in 0 ..< 100 where viewModel.boardList != expected {
            await Task.yield()
        }
        #expect(viewModel.boardList == expected)
    }

}

// MARK: - 複数選択・一括操作

extension HouseworkBoardViewModelTest.SelectionCase {

    @Test("選択モードに入ると、何も選んでいない状態から始める")
    func selectingStarted() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.selectingChanged(true))

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList(), isSelecting: true))
    }

    @Test("選択モードでないときは、家事を選べない")
    func selectionIgnoredWhenNotSelecting() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.selectionChanged(["laundry"]))

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList()))
    }

    @Test("まとめて完了にすると、すぐに選択モードを抜け、完了にできたらほめる件数とポイントを出す")
    func bulkComplete() async {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()
        viewModel.send(.selectingChanged(true))
        viewModel.send(.selectionChanged(["laundry"]))

        // Act

        viewModel.send(.bulkActionTapped(.complete))
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkBoardViewModel.State(
            dateList: fixture.dateList(),
            lastBulkCompletion: .init(completedCount: 1, point: 10),
            bulkCompletionCount: 1
        )
        #expect(viewModel.state == expected)
    }

    @Test("一括操作の書き込みに失敗すると、エラーを出す")
    func bulkFails() async {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel(commandClient: .init(complete: { _, _ in throw DomainError.noNetwork }))
        viewModel.send(.selectingChanged(true))
        viewModel.send(.selectionChanged(["laundry"]))

        // Act

        viewModel.send(.bulkActionTapped(.complete))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList(), error: .noNetwork))
    }

    @Test("ハートを押して初めてありがとうを伝えると、ありがとうの演出を出す")
    func thanksTapped() async {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.thanksTapped(id: "cooking"))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList(), thanksFeedbackCount: 1))
    }

}

// MARK: - 購読

extension HouseworkBoardViewModelTest.SubscriptionCase {

    @Test("画面を出すと、家事とメンバーの購読を始める")
    func appearedStartsSubscription() async {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.appeared)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(fixture.subscriptionCalls.value == [.start])
    }

    @Test("「再読み込み」を押すと、家事の購読を張り直し、張り直し終えたら読み込み中を消す")
    func retryRestartsSubscription() async {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.retryTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(fixture.subscriptionCalls.value == [.restart])
        #expect(viewModel.state == .init(dateList: fixture.dateList()))
    }

}
