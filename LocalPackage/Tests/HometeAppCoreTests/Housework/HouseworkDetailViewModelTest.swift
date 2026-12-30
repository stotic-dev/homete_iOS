//
//  HouseworkDetailViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Observation
import Testing

@MainActor
struct HouseworkDetailViewModelTest {

    private let tomorrow = Date.previewDate(year: 2026, month: 1, day: 2)
    private let laundry = HouseworkItem.makeForTest(
        id: "laundry",
        indexedDate: .previewDate(year: 2026, month: 1, day: 1),
        title: "洗濯",
        point: 10
    )
    /// 同居人が完了にした家事
    private let completedByPartner = HouseworkItem.makeForTest(
        id: "laundry",
        indexedDate: .previewDate(year: 2026, month: 1, day: 1),
        title: "洗濯",
        point: 10,
        state: .completed,
        executorId: "partner"
    )

    // MARK: - アクション

    @Test("未完了の家事は、「完了にする」を単独のボタンに、お願いする・別の日へまわす・「やらない」をメニューに出す")
    func actionsForIncompleteItem() {
        // Act

        let viewModel = makeViewModel(item: laundry)

        // Assert

        #expect(viewModel.primaryAction == .complete)
        #expect(viewModel.menuActions == [.request, .postpone, .remove])
    }

    @Test("「完了にする」を押すと、その家事を完了にするシートを開いた直後の状態で出す")
    func completeTappedPresentsCompletion() {
        // Arrange

        let viewModel = makeViewModel(item: laundry)

        // Act

        viewModel.send(.actionTapped(.complete))

        // Assert

        let expectedItem = HouseworkBoardItem(originalItem: laundry, isRegistered: true)
        let expectedState = HouseworkCompleteViewModel.State(
            allocation: .init(memberIds: ["own", "partner"], selectedIds: ["own"], basePoint: 10)
        )
        #expect(viewModel.completion?.item == expectedItem)
        #expect(viewModel.completion?.state == expectedState)
    }

    @Test("今の家事に出していないアクションは受け付けない")
    func ignoresUnavailableAction() async {
        // Arrange

        let redone = TestBox<[String]>(value: [])
        let viewModel = makeViewModel(item: laundry, commandClient: .init(redo: { houseworkId, _ in
            redone.value.append(houseworkId)
        }))

        // Act

        viewModel.send(.actionTapped(.redo))
        await tasks.waitUntilIdle()

        // Assert

        #expect(redone.value == [])
        #expect(viewModel.state == .init(item: .init(originalItem: laundry, isRegistered: true)))
    }

    @Test("完了にする前に下へスワイプすると、完了にするシートを閉じ、シートのViewModelも閉じる")
    func completionDismissedClosesCompletion() {
        // Arrange

        let viewModel = makeViewModel(item: laundry)
        viewModel.send(.actionTapped(.complete))
        let completion = viewModel.completion

        // Act

        viewModel.send(.completionDismissed)

        // Assert

        #expect(viewModel.completion == nil)
        #expect(completion?.isClosed == true)
    }

    @Test("完了にしたら、完了にするシートを閉じる")
    func completionFinishedClosesCompletion() async {
        // Arrange

        let viewModel = makeViewModel(item: laundry)
        viewModel.send(.actionTapped(.complete))
        viewModel.completion?.send(.completeTapped)
        await tasks.waitUntilIdle()

        // Act

        viewModel.completion?.send(.praiseFinished)

        // Assert

        #expect(viewModel.completion == nil)
    }

    @Test("完了にするシートを閉じた後に完了が失敗したら、家事を未完了に戻し、家事詳細で失敗を出す")
    func completionFailedAfterClose_showsError() async {
        // Arrange

        let viewModel = makeViewModel(
            item: laundry,
            storedItems: [laundry],
            commandClient: .init(complete: { _, _ in throw DomainError.noNetwork })
        )
        viewModel.send(.actionTapped(.complete))
        viewModel.completion?.send(.completeTapped)
        viewModel.completion?.send(.praiseFinished)

        // Act

        await tasks.waitUntilIdle()

        // Assert

        #expect(CompletionFailureResult(isPresentingCompletion: viewModel.completion != nil, state: viewModel.state)
            == .init(
                isPresentingCompletion: false,
                state: .init(item: .init(originalItem: laundry, isRegistered: true), error: .noNetwork)
            ))
    }

    @Test("「やらない」にすると、その家事を「やらない」にして、呼び出し側へ返す")
    func removeFinishes() async {
        // Arrange

        let skipped = TestBox<[HouseworkSkipCommand]>(value: [])
        var outcomes: [HouseworkDetailViewModel.Outcome] = []
        let viewModel = makeViewModel(
            item: laundry,
            commandClient: .init(skip: { commands, _ in skipped.value += commands }),
            onFinish: { outcomes.append($0) }
        )

        // Act

        viewModel.send(.actionTapped(.remove))
        await tasks.waitUntilIdle()

        // Assert

        #expect(skipped.value == [.init(item: laundry, isRegistered: true)])
        #expect(outcomes == [.removed])
    }

    @Test("やり直しに失敗したら、処理の途中の表示を消して失敗を出す")
    func redoFailed() async {
        // Arrange

        let viewModel = makeViewModel(item: completedByPartner, commandClient: .init(redo: { _, _ in
            throw DomainError.noNetwork
        }))

        // Act

        viewModel.send(.actionTapped(.redo))
        await tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkDetailViewModel.State(
            item: .init(originalItem: completedByPartner, isRegistered: true),
            error: .noNetwork
        )
        #expect(viewModel.state == expected)
    }

    @Test(
        "まだ登録されていない家事を「やらない」にして失敗したら、楽観的に取り込んだ家事をやめて、未登録のまま開いた状態に戻す",
        .timeLimit(.minutes(1))
    )
    func removeUnregisteredFailed_revertsToUnregistered() async {
        // Arrange

        let release = AsyncStream<Void>.makeStream()
        let store = HouseworkListStore(
            houseworkCommandClient: .init(skip: { _, _ in
                for await _ in release.stream {
                    break
                }
                throw DomainError.noNetwork
            }),
            calendar: .japanese,
            now: { [fixture] in fixture.today }
        )
        let viewModel = fixture.makeViewModel(item: laundry, store: store, isRegistered: false)
        viewModel.send(.actionTapped(.remove))
        // 楽観的に一覧へ出した「やらない」の家事を、登録済みとして取り込むまで待つ
        while !viewModel.state.item.isRegistered {
            await nextStateChange(of: viewModel)
        }

        // Act

        release.continuation.yield()
        while viewModel.state.item.isRegistered || viewModel.state.error == nil {
            await nextStateChange(of: viewModel)
        }

        // Assert

        let expected = HouseworkDetailViewModel.State(
            item: .init(originalItem: laundry, isRegistered: false),
            error: .noNetwork
        )
        #expect(viewModel.state == expected)
        await tasks.waitUntilIdle()
    }

    @Test("処理が終わって呼び出し側へ返した後は、操作を受け付けない")
    func ignoresActionAfterFinished() async {
        // Arrange

        let viewModel = makeViewModel(item: laundry)
        viewModel.send(.actionTapped(.remove))
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.actionTapped(.complete))

        // Assert

        #expect(viewModel.completion == nil)
        #expect(viewModel.isClosed)
    }

    // MARK: - 別の日へまわす

    @Test("選んだ日へまわすのは、カレンダーが閉じきってからにする")
    func postponeDateSelectedWaitsForDisappear() {
        // Arrange

        let viewModel = makeViewModel(item: laundry)
        viewModel.send(.actionTapped(.postpone))

        // Act

        viewModel.send(.postponeDateSelected(tomorrow))

        // Assert

        let expected = HouseworkDetailViewModel.State(
            item: .init(originalItem: laundry, isRegistered: true),
            pendingPostponeDate: tomorrow
        )
        #expect(viewModel.state == expected)
    }

    @Test("カレンダーが閉じきったら選んだ日へまわし、まわせたら呼び出し側へ返す")
    func postponeFinishes() async {
        // Arrange

        var outcomes: [HouseworkDetailViewModel.Outcome] = []
        let viewModel = makeViewModel(item: laundry, onFinish: { outcomes.append($0) })
        viewModel.send(.actionTapped(.postpone))
        viewModel.send(.postponeDateSelected(tomorrow))

        // Act

        viewModel.send(.sheetDisappeared(.postponeDatePicker))
        await tasks.waitUntilIdle()

        // Assert

        #expect(outcomes == [.postponed])
    }

    @Test("まわす先に同じ名前の家事があるときは、まわさずに確認のアラートを出す")
    func postponeNeedsConfirmation() async {
        // Arrange

        let sameTitle = HouseworkItem.makeForTest(
            id: "laundry-tomorrow",
            indexedDate: .previewDate(year: 2026, month: 1, day: 2),
            title: "洗濯"
        )
        let viewModel = makeViewModel(item: laundry, storedItems: [sameTitle])
        viewModel.send(.actionTapped(.postpone))
        viewModel.send(.postponeDateSelected(tomorrow))

        // Act

        viewModel.send(.sheetDisappeared(.postponeDatePicker))
        await tasks.waitUntilIdle()

        // Assert

        let item = HouseworkBoardItem(originalItem: laundry, isRegistered: true)
        let expected = HouseworkDetailViewModel.State(
            item: item,
            postponeConfirmation: .init(item: item, destination: tomorrow, reason: .sameTitle)
        )
        #expect(viewModel.state == expected)
    }

    @Test("確認のアラートで了承したらまわし、まわせたら呼び出し側へ返す")
    func postponeConfirmedFinishes() async {
        // Arrange

        let sameTitle = HouseworkItem.makeForTest(
            id: "laundry-tomorrow",
            indexedDate: .previewDate(year: 2026, month: 1, day: 2),
            title: "洗濯"
        )
        var outcomes: [HouseworkDetailViewModel.Outcome] = []
        let viewModel = makeViewModel(item: laundry, storedItems: [sameTitle], onFinish: { outcomes.append($0) })
        viewModel.send(.actionTapped(.postpone))
        viewModel.send(.postponeDateSelected(tomorrow))
        viewModel.send(.sheetDisappeared(.postponeDatePicker))
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.postponeConfirmed(.init(
            item: .init(originalItem: laundry, isRegistered: true),
            destination: tomorrow,
            reason: .sameTitle
        )))
        await tasks.waitUntilIdle()

        // Assert

        #expect(outcomes == [.postponed])
    }

    // MARK: - 家事の一覧の変化

    @Test("家事の一覧でこの家事が変わったら、表示している家事を最新の記録に合わせる")
    func syncsItemWithStore() async {
        // Arrange

        let (stream, continuation) = AsyncThrowingStream<[HouseworkItem], Error>.makeStream()
        let viewModel = await makeObservingViewModel(item: laundry, stream: stream)

        // Act

        continuation.yield([completedByPartner])

        // Assert

        let expected = HouseworkDetailViewModel.State(item: .init(originalItem: completedByPartner, isRegistered: true))
        for _ in 0 ..< 100 where viewModel.state != expected {
            await Task.yield()
        }
        #expect(viewModel.state == expected)
        #expect(viewModel.storeSyncCount == 1)
    }

    @Test("別の日へまわした元の日の記録には、表示している家事を合わせない")
    func ignoresPostponedRecord() async {
        // Arrange

        let (stream, continuation) = AsyncThrowingStream<[HouseworkItem], Error>.makeStream()
        let viewModel = await makeObservingViewModel(item: laundry, stream: stream)
        let postponedRecord = HouseworkItem.makeForTest(
            id: "laundry",
            indexedDate: .previewDate(year: 2026, month: 1, day: 1),
            title: "洗濯",
            point: 10,
            state: .notTodo,
            postponedTo: .init(value: .previewDate(year: 2026, month: 1, day: 2))
        )

        // Act

        continuation.yield([postponedRecord])

        // Assert

        // 一覧の変化がViewModelに届くまで、各タスクに実行機会を与える
        for _ in 0 ..< 100 {
            await Task.yield()
        }
        #expect(viewModel.state == .init(item: .init(originalItem: laundry, isRegistered: true)))
        #expect(viewModel.storeSyncCount == 0)
    }

    // MARK: - Helper

    private let fixture = HouseworkDetailViewModelFixture()

    private var tasks: TaskTracker {
        fixture.tasks
    }

    private func makeViewModel(
        item: HouseworkItem,
        storedItems: [HouseworkItem] = [],
        commandClient: HouseworkCommandClient = .previewValue,
        onFinish: @escaping @MainActor (HouseworkDetailViewModel.Outcome) -> Void = { _ in }
    ) -> HouseworkDetailViewModel {
        fixture.makeViewModel(item: item, storedItems: storedItems, commandClient: commandClient, onFinish: onFinish)
    }

    /// 表示の状態が次に変わるまで待つ
    private func nextStateChange(of viewModel: HouseworkDetailViewModel) async {
        await withCheckedContinuation { continuation in
            withObservationTracking {
                _ = viewModel.state
            } onChange: {
                continuation.resume()
            }
        }
    }

    /// 家事のリスナーに`stream`を流すStoreで作る
    private func makeObservingViewModel(
        item: HouseworkItem,
        stream: AsyncThrowingStream<[HouseworkItem], Error>
    ) async -> HouseworkDetailViewModel {
        let manager = HouseworkManager(houseworkClient: .init(
            snapshotListenerHandler: { _, _, _, _ in stream },
            fetchItemsHandler: { _, _, _ in [] }
        ))
        let viewModel = fixture.makeViewModel(item: item, store: HouseworkListStore(houseworkManager: manager))
        await manager.setupObserver(
            currentTime: fixture.today,
            cohabitantId: "cohabitant",
            calendar: .japanese,
            storagePolicy: .premium
        )
        return viewModel
    }

}

private struct CompletionFailureResult: Equatable {

    let isPresentingCompletion: Bool
    let state: HouseworkDetailViewModel.State

}
