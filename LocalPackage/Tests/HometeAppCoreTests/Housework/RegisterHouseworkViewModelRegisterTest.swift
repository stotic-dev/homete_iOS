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

    @Test("お願いする人を選んで登録すると、登録した家事を登録済みとしてお願いし、登録したことを返す")
    func registerWithRequestee() async {
        // Arrange

        let sent = TestBox<[RequestCall]>(value: [])
        var outcomes: [RegisterHouseworkViewModel.Outcome] = []
        let viewModel = fixture.makeViewModel(
            commandClient: .init(request: { commands, requesteeId, cohabitantId in
                sent.value.append(.init(commands: commands, requesteeId: requesteeId, cohabitantId: cohabitantId))
            }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.titleChanged("ゴミ出し"))
        viewModel.send(.requesteeSelected("partner"))

        // Act

        viewModel.send(.registerTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expectedItem = HouseworkItem(
            id: "id-1",
            indexedDate: .init(value: fixture.today),
            title: "ゴミ出し",
            point: 10,
            state: .incomplete,
            executors: [],
            effort: .normal,
            executedAt: nil,
            templateHouseworkItemId: nil
        )
        let expected = [RequestCall(
            commands: [.init(item: expectedItem, isRegistered: true)],
            requesteeId: "partner",
            cohabitantId: "cohabitant"
        )]
        #expect(sent.value == expected)
        #expect(outcomes == [.registered])
    }

    @Test("お願いする人を選ばずに登録すると、お願いしない")
    func registerWithoutRequestee() async {
        // Arrange

        let sent = TestBox<[RequestCall]>(value: [])
        let viewModel = fixture.makeViewModel(commandClient: .init(request: { commands, requesteeId, cohabitantId in
            sent.value.append(.init(commands: commands, requesteeId: requesteeId, cohabitantId: cohabitantId))
        }))
        viewModel.send(.titleChanged("ゴミ出し"))

        // Act

        viewModel.send(.registerTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(sent.value == [])
    }

    @Test("その日の家事を入力していれば、お願いする人を選べる")
    func canSelectRequestee_withOneOffEntry() {
        // Arrange

        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.titleChanged("ゴミ出し"))

        // Assert

        #expect(viewModel.canSelectRequestee)
    }

    @Test("くり返す家事だけを入力しているときは、お願いしないので、お願いする人を選べない")
    func canSelectRequestee_recurringOnly() {
        // Arrange

        let viewModel = fixture.makeViewModel()
        viewModel.send(.titleChanged("ゴミ出し"))

        // Act

        viewModel.send(.recurrenceChanged(.init(kind: .daily)))

        // Assert

        #expect(!viewModel.canSelectRequestee)
    }

    @Test("自分をお願いする人に選ぼうとしても、選ばない")
    func requesteeSelectedIgnoresOwn() {
        // Arrange

        let viewModel = fixture.makeViewModel()

        // Act

        viewModel.send(.requesteeSelected("own"))

        // Assert

        let expected = RegisterHouseworkViewModel.State(
            draft: .init(input: fixture.initialInput),
            selectedTab: .manual
        )
        #expect(viewModel.state == expected)
    }

    @Test("お願いだけ失敗したら、お願いできなかったことを伝える")
    func requestFailed() async {
        // Arrange

        var outcomes: [RegisterHouseworkViewModel.Outcome] = []
        let viewModel = fixture.makeViewModel(
            commandClient: .init(request: { _, _, _ in throw DomainError.noNetwork }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.titleChanged("ゴミ出し"))
        viewModel.send(.requesteeSelected("partner"))

        // Act

        viewModel.send(.registerTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        var input = fixture.initialInput
        input.title = "ゴミ出し"
        let expected = RegisterHouseworkViewModel.State(
            draft: .init(input: input),
            selectedTab: .manual,
            presentation: .requestFailureAlert(alsoFrequentSaveFailed: false),
            history: .init(items: [.init(title: "ゴミ出し", point: 10)]),
            requesteeId: "partner"
        )
        #expect(viewModel.state == expected)
        #expect(outcomes == [])
    }

    @Test("お願いできなかったことを伝えるアラートでOKを押すと、登録した結果として閉じる")
    func requestFailureConfirmedFinishes() {
        // Arrange

        var outcomes: [RegisterHouseworkViewModel.Outcome] = []
        let viewModel = fixture.makeViewModel(onFinish: { outcomes.append($0) })

        // Act

        viewModel.send(.requestFailureConfirmed(alsoFrequentSaveFailed: false))

        // Assert

        #expect(outcomes == [.registered])
    }

    @Test("いつもの家事への保存にも失敗していたら、OKの後に保存できなかったことを続けて伝える")
    func requestFailureConfirmedShowsFrequentSaveFailure() {
        // Arrange

        var outcomes: [RegisterHouseworkViewModel.Outcome] = []
        let viewModel = fixture.makeViewModel(onFinish: { outcomes.append($0) })

        // Act

        viewModel.send(.requestFailureConfirmed(alsoFrequentSaveFailed: true))

        // Assert

        let expected = RegisterHouseworkViewModel.State(
            draft: .init(input: fixture.initialInput),
            selectedTab: .manual,
            presentation: .frequentSaveFailureAlert
        )
        #expect(viewModel.state == expected)
        #expect(outcomes == [])
    }

    // MARK: - Helper

    private struct RequestCall: Equatable {

        let commands: [HouseworkRequestCommand]
        let requesteeId: String
        let cohabitantId: String

    }

    private let fixture = RegisterHouseworkViewModelFixture()

}
