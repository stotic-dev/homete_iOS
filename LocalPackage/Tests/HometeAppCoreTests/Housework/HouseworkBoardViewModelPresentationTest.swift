//
//  HouseworkBoardViewModelPresentationTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

enum HouseworkBoardViewModelPresentationTest {

    @MainActor struct ItemCase {}
    @MainActor struct SheetCase {}
    @MainActor struct PendingRouteCase {}

}

// MARK: - 家事の行の操作

extension HouseworkBoardViewModelPresentationTest.ItemCase {

    @Test("家事を押すと、その家事の詳細を開く")
    func itemTapped() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.itemTapped(id: "laundry"))

        // Assert

        let expected = HouseworkBoardViewModel.State(
            dateList: fixture.dateList(),
            detailPath: [.init(originalItem: fixture.laundry, isRegistered: true)]
        )
        #expect(viewModel.state == expected)
    }

    @Test("もう一度やって保存される前の仮の行を押しても、詳細を開かずに、保存を待つよう伝える", .timeLimit(.minutes(1)))
    func unsavedItemTapped_showsNotSavedYet() async throws {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let release = AsyncStream<Void>.makeStream()
        let store = HouseworkListStore(
            houseworkCommandClient: .init(redo: { _, _ in
                for await _ in release.stream {
                    break
                }
            }),
            calendar: .japanese,
            now: { [today = fixture.today] in today },
            items: [.init(items: [fixture.cooking], metaData: .init(indexedDate: fixture.cooking.indexedDate))],
            idGenerator: { "temporary" }
        )
        let viewModel = fixture.makeViewModel(store: store)
        viewModel.send(.stateSelected(.completed))
        let redo = Task {
            try await store.redo(
                target: fixture.cooking,
                reporter: fixture.account,
                cohabitantId: "cohabitant",
                step: .board
            )
        }
        // 楽観的に足した仮の行が、ボードに並ぶまで待つ
        while !viewModel.boardList.items.contains(where: { $0.id == "temporary" }) {
            await Task.yield()
        }

        // Act

        viewModel.send(.itemTapped(id: "temporary"))

        // Assert

        let expected = HouseworkBoardViewModel.State(
            dateList: fixture.dateList(),
            selectedState: .completed,
            error: .houseworkNotSavedYet
        )
        #expect(viewModel.state == expected)
        release.continuation.yield()
        try await redo.value
    }

    @Test("「完了にする」を押すと、その家事を完了にするシートを出す")
    func completeTapped() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.completeTapped(id: "laundry"))

        // Assert

        #expect(viewModel.completion?.item == HouseworkBoardItem(originalItem: fixture.laundry, isRegistered: true))
    }

    @Test("メニューで「ありがとう」を選ぶと、ありがとうのシートを出す")
    func menuThanksPresentsSheet() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.menuActionSelected(.sendThanks, id: "cooking"))

        // Assert

        let expected = HouseworkBoardViewModel.State(
            dateList: fixture.dateList(),
            sheet: .thanks(.init(originalItem: fixture.cooking, isRegistered: true))
        )
        #expect(viewModel.state == expected)
    }

    @Test("メニューで「やらない」を選ぶと、クイックアクションで「やらない」にする")
    func menuRemoveIsForwarded() async {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let calls = TestBox<[[HouseworkSkipCommand]]>(value: [])
        let viewModel = fixture.makeViewModel(
            commandClient: .init(skip: { commands, _ in calls.value.append(commands) })
        )

        // Act

        viewModel.send(.menuActionSelected(.remove, id: "laundry"))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(calls.value == [[.init(item: fixture.laundry, isRegistered: true)]])
    }

    @Test("未登録のテンプレートの家事は、購読の更新で並べ直してもIDが変わらず、開いていたメニューの操作が届く")
    func templateItemMenuAfterStoreUpdate() async throws {
        // Arrange

        var fixture = HouseworkBoardViewModelFixture()
        let templateItem = HouseworkTemplateItem(
            id: .init(id: "trash"),
            title: "ゴミ出し",
            point: 5,
            updatedAt: fixture.yesterday
        )
        // 2026-01-01は木曜日
        fixture.templateContext = .init(
            metadata: nil,
            houseworkTemplate: [.init(dayOfWeek: .thursday, items: [templateItem])]
        )
        let calls = TestBox<[[HouseworkSkipCommand]]>(value: [])
        let (stream, continuation) = AsyncThrowingStream<[HouseworkItem], Error>.makeStream()
        let manager = HouseworkManager(houseworkClient: .init(
            snapshotListenerHandler: { _, _, _, _ in stream },
            fetchItemsHandler: { _, _, _ in [] }
        ))
        let viewModel = fixture.makeViewModel(store: HouseworkListStore(
            houseworkCommandClient: .init(skip: { commands, _ in calls.value.append(commands) }),
            houseworkManager: manager
        ))
        await manager.setupObserver(
            currentTime: fixture.today,
            cohabitantId: "cohabitant",
            calendar: .japanese,
            storagePolicy: .premium
        )
        // メニューを開いた時点の行のID
        let menuItemId = try #require(viewModel.boardList.items.first?.id)
        continuation.yield([fixture.laundry])
        for _ in 0 ..< 100 where viewModel.boardList.items.count != 2 {
            await Task.yield()
        }

        // Act

        viewModel.send(.menuActionSelected(.remove, id: menuItemId))
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkItem(
            id: "template-trash-20260101",
            title: "ゴミ出し",
            point: 5,
            metaData: .init(selectedDate: fixture.today, calendar: .japanese),
            templateHouseworkItemId: .init(id: "trash"),
            memo: nil
        )
        #expect(calls.value == [[.init(item: expected, isRegistered: false)]])
    }

    @Test("完了にする前に下へスワイプすると、シートを閉じ、シートのViewModelも閉じる")
    func completionDismissed() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()
        viewModel.send(.completeTapped(id: "laundry"))
        let completion = viewModel.completion

        // Act

        viewModel.send(.completionDismissed)

        // Assert

        #expect(viewModel.completion == nil)
        #expect(completion?.isClosed == true)
    }

    @Test("完了にして演出を見せ終わると、応答を待たずにシートを閉じる")
    func praiseFinishedClosesCompletionBeforeResponse() async {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let response = AsyncStream<Void>.makeStream()
        let viewModel = fixture.makeViewModel(commandClient: .init(complete: { commands, _ in
            for await _ in response.stream {
                break
            }
            return commands.map { .init(houseworkId: $0.item.id, executors: [.solo(userId: "own", point: 10)]) }
        }))
        viewModel.send(.completeTapped(id: "laundry"))
        viewModel.completion?.send(.completeTapped)

        // Act

        viewModel.completion?.send(.praiseFinished)

        // Assert

        #expect(viewModel.completion == nil)
        response.continuation.yield()
        await fixture.tasks.waitUntilIdle()
    }

    @Test("シートを閉じた後に完了が失敗したら、家事を未完了に戻し、まとめての操作の失敗と同じくボードで失敗を出す")
    func completionFailedAfterClose_showsBoardError() async {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel(commandClient: .init(complete: { _, _ in throw DomainError.noNetwork }))
        viewModel.send(.completeTapped(id: "laundry"))
        viewModel.completion?.send(.completeTapped)
        viewModel.completion?.send(.praiseFinished)

        // Act

        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(CompletionFailureResult(
            isPresentingCompletion: viewModel.completion != nil,
            error: viewModel.state.error,
            laundry: viewModel.boardList.items.first { $0.id == "laundry" }?.originalItem
        ) == .init(isPresentingCompletion: false, error: .noNetwork, laundry: fixture.laundry))
    }

}

private struct CompletionFailureResult: Equatable {

    let isPresentingCompletion: Bool
    let error: DomainError?
    let laundry: HouseworkItem?

}

// MARK: - シート・全画面の画面

extension HouseworkBoardViewModelPresentationTest.SheetCase {

    @Test("追加ボタンを押すと、家事の登録のシートを出す")
    func addTapped() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.addTapped)

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList(), sheet: .register))
    }

    @Test("ほかのシートを出している間は、別のシートを出さない")
    func addIgnoredWhilePresenting() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()
        viewModel.send(.completeTapped(id: "laundry"))

        // Act

        viewModel.send(.addTapped)

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList()))
    }

    @Test("カレンダーで日を選ぶと、その日を選んでカレンダーを閉じる")
    func datePickerDateSelected() async {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()
        viewModel.send(.yearMonthTapped)

        // Act

        viewModel.send(.datePickerDateSelected(fixture.yesterday))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList(selectedDate: fixture.yesterday)))
    }

    @Test("カレンダーの「上限を増やす」を押すと、カレンダーを閉じ、まだペイウォールは出さない")
    func datePickerStorageLimitTapped() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()
        viewModel.send(.yearMonthTapped)

        // Act

        viewModel.send(.datePickerStorageLimitTapped)

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList(), hasPendingDatePickerPaywall: true))
    }

    @Test("カレンダーの「上限を増やす」で閉じたカレンダーが閉じきると、ペイウォールを出す")
    func datePickerDisappearedPresentsPaywall() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()
        viewModel.send(.yearMonthTapped)
        viewModel.send(.datePickerStorageLimitTapped)

        // Act

        viewModel.send(.sheetDisappeared(.datePicker))

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList(), fullScreen: .paywall(.boardDatePicker)))
    }

    @Test("日付の一覧の「上限を増やす」を押すと、ペイウォールを出す")
    func storageLimitTapped() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.storageLimitTapped)

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList(), fullScreen: .paywall(.boardStorageLimit)))
    }

    @Test("ありがとうのシートで初めてありがとうを伝え、シートが閉じきると、ありがとうの演出を出す")
    func thanksSheetDisappearedShowsFeedback() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()
        viewModel.send(.menuActionSelected(.sendThanks, id: "cooking"))
        viewModel.send(.thanksFirstSent)
        viewModel.send(.sheetDismissed)

        // Act

        viewModel.send(.sheetDisappeared(.thanks))

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList(), thanksFeedbackCount: 1))
    }

}

// MARK: - 通知・App Intentから開く画面

extension HouseworkBoardViewModelPresentationTest.PendingRouteCase {

    @Test("通知から開く家事があると、その家事の日に切り替えて詳細を開く")
    func pendingDetailOpensDetail() async {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()
        fixture.pendingRouteStore.store(.houseworkDetail(houseworkId: "cleaning"))

        // Act

        viewModel.send(.pendingRouteChanged)
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkBoardViewModel.State(
            dateList: fixture.dateList(selectedDate: fixture.yesterday),
            detailPath: [.init(originalItem: fixture.cleaning, isRegistered: true)]
        )
        #expect(viewModel.state == expected)
        #expect(fixture.pendingRouteStore.pendingRoute == nil)
    }

    @Test("App Intentから完了シートを開く家事があると、今日の未完了の一覧に切り替えて完了にするシートを出す")
    func pendingCompleteOpensCompletion() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()
        viewModel.send(.stateSelected(.completed))
        fixture.pendingRouteStore.store(.houseworkComplete(houseworkTitle: "洗濯"))

        // Act

        viewModel.send(.pendingRouteChanged)

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList()))
        #expect(viewModel.completion?.item == HouseworkBoardItem(originalItem: fixture.laundry, isRegistered: true))
    }

    @Test("ほかのシートを出している間は、完了にするシートを開くのを待つ")
    func pendingCompleteWaitsWhilePresenting() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()
        viewModel.send(.addTapped)
        fixture.pendingRouteStore.store(.houseworkComplete(houseworkTitle: "洗濯"))

        // Act

        viewModel.send(.pendingRouteChanged)

        // Assert

        #expect(viewModel.completion == nil)
        #expect(fixture.pendingRouteStore.pendingRoute == .houseworkComplete(houseworkTitle: "洗濯"))
    }

    @Test("カレンダーで選んでいる日を選び直して閉じると、待っていた完了にするシートを出す")
    func pendingCompleteOpensAfterDatePickerClosedWithSameDate() {
        // Arrange

        let fixture = HouseworkBoardViewModelFixture()
        let viewModel = fixture.makeViewModel()
        viewModel.send(.yearMonthTapped)
        fixture.pendingRouteStore.store(.houseworkComplete(houseworkTitle: "洗濯"))
        viewModel.send(.pendingRouteChanged)

        // Act

        viewModel.send(.datePickerDateSelected(fixture.today))

        // Assert

        #expect(viewModel.state == .init(dateList: fixture.dateList()))
        #expect(viewModel.completion?.item == HouseworkBoardItem(originalItem: fixture.laundry, isRegistered: true))
    }

}
