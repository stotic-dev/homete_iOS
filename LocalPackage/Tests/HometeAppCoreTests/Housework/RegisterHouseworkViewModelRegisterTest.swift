//
//  RegisterHouseworkViewModelRegisterTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

/// 家事の登録シートで、登録予定リストをまとめて登録する
@MainActor
struct RegisterHouseworkViewModelRegisterTest {

    @Test("登録すると、その日の家事として書き込み、入力履歴に残して、登録したことを返す")
    func registerWritesItems() async {
        // Arrange

        let written = TestBox<[[HouseworkItem]]>(value: [])
        let savedHistory = TestBox<[HouseworkHistoryList]>(value: [])
        var outcomes: [RegisterHouseworkViewModel.Outcome] = []
        let viewModel = fixture.makeViewModel(
            houseworkClient: .init(createItemsHandler: { items, _ in written.value.append(items) }),
            historyClient: .init(save: { savedHistory.value.append($0) }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.titleChanged("ゴミ出し"))

        // Act

        viewModel.send(.registerTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expectedItems: [[HouseworkItem]] = [[
            HouseworkItem(
                id: "id-1",
                indexedDate: .init(value: fixture.today),
                title: "ゴミ出し",
                point: 10,
                state: .incomplete,
                executors: [],
                effort: .normal,
                executedAt: nil,
                templateHouseworkItemId: nil,
                createdAt: fixture.today
            ),
        ]]
        #expect(written.value == expectedItems)
        #expect(savedHistory.value == [.init(items: [.init(title: "ゴミ出し", point: 10)])])
        #expect(outcomes == [.registered])
    }

    @Test("登録に失敗したら、登録予定を残したまま失敗を出し、閉じない")
    func registerFailed() async {
        // Arrange

        var outcomes: [RegisterHouseworkViewModel.Outcome] = []
        let viewModel = fixture.makeViewModel(
            houseworkClient: .init(createItemsHandler: { _, _ in throw DomainError.noNetwork }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.titleChanged("ゴミ出し"))

        // Act

        viewModel.send(.registerTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        var input = fixture.initialInput
        input.title = "ゴミ出し"
        let expected = RegisterHouseworkViewModel.State(
            draft: .init(input: input),
            selectedTab: .manual,
            history: .init(items: [.init(title: "ゴミ出し", point: 10)]),
            error: .noNetwork
        )
        #expect(viewModel.state == expected)
        #expect(outcomes == [])
    }

    @Test("登録予定が無いときは、登録を押しても書き込まない")
    func registerWithoutEntriesDoesNotWrite() async {
        // Arrange

        let written = TestBox<[[HouseworkItem]]>(value: [])
        let viewModel = fixture.makeViewModel(
            houseworkClient: .init(createItemsHandler: { items, _ in written.value.append(items) })
        )

        // Act

        viewModel.send(.registerTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(written.value == [])
    }

    @Test("「いつもの家事に保存する」をオンにして登録すると、いつもの家事にも保存する")
    func registerSavesAsFrequent() async {
        // Arrange

        let upserted = TestBox<[[FrequentHouseworkItem]]>(value: [])
        var outcomes: [RegisterHouseworkViewModel.Outcome] = []
        let viewModel = fixture.makeViewModel(
            frequentClient: .init(upsertItems: { items, _ in upserted.value.append(items) }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.titleChanged("ゴミ出し"))
        viewModel.send(.savesAsFrequentChanged(true))

        // Act

        viewModel.send(.registerTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expectedItems: [[FrequentHouseworkItem]] = [[
            .init(
                id: "frequent-1",
                title: "ゴミ出し",
                point: 10,
                categoryId: nil,
                sortOrder: 0,
                createdAt: fixture.today,
                updatedAt: fixture.today
            ),
        ]]
        #expect(upserted.value == expectedItems)
        #expect(outcomes == [.registered])
    }

    @Test("いつもの家事への保存だけ失敗したら、保存できなかったことを伝え、OKで登録した結果として閉じる")
    func frequentSaveFailed() async {
        // Arrange

        var outcomes: [RegisterHouseworkViewModel.Outcome] = []
        let viewModel = fixture.makeViewModel(
            frequentClient: .init(upsertItems: { _, _ in throw DomainError.noNetwork }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.titleChanged("ゴミ出し"))
        viewModel.send(.savesAsFrequentChanged(true))
        viewModel.send(.registerTapped)
        await fixture.tasks.waitUntilIdle()
        var input = fixture.initialInput
        input.title = "ゴミ出し"
        input.savesAsFrequent = true
        let expectedAlert = RegisterHouseworkViewModel.State(
            draft: .init(input: input),
            selectedTab: .manual,
            presentation: .frequentSaveFailureAlert,
            history: .init(items: [.init(title: "ゴミ出し", point: 10)])
        )
        let stateBeforeConfirm = viewModel.state

        // Act

        viewModel.send(.frequentSaveFailureConfirmed)

        // Assert

        #expect(stateBeforeConfirm == expectedAlert)
        #expect(outcomes == [.registered])
    }

    // MARK: - Helper

    private let fixture = RegisterHouseworkViewModelFixture()

}
