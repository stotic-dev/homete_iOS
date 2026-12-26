//
//  FrequentHouseworkImportViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

enum FrequentHouseworkImportViewModelTest {

    @MainActor struct SelectionCase {}
    @MainActor struct ImportCase {}

}

// MARK: - 組み立て

@MainActor
private struct ImportFixture {

    let backend = FakeFrequentHouseworkBackend()
    let analyticsEvents = TestBox<[AnalyticsEvent]>(value: [])
    let tasks = TaskTracker()
    let outcomes = TestBox<[FrequentHouseworkImportViewModel.Outcome]>(value: [])
    let viewModel: FrequentHouseworkImportViewModel

    init(context: FrequentHouseworkContext = frequentTestContext, isPremium: Bool = false) {
        let outcomes = outcomes
        viewModel = .init(
            context: .init(
                cohabitantId: frequentTestCohabitantId,
                isPremium: isPremium,
                templateDays: frequentTestTemplateDays
            ),
            store: makeFrequentTestStore(backend: backend, context: context, analyticsEvents: analyticsEvents),
            tasks: tasks,
            onFinish: { outcomes.value.append($0) }
        )
    }

}

// MARK: - 選ぶ

extension FrequentHouseworkImportViewModelTest.SelectionCase {

    @Test("テンプレートの家事を候補にし、登録済みの家事は選んだ状態で出す")
    func candidates() {
        // Act

        let fixture = ImportFixture()

        // Assert

        let expected: [FrequentHouseworkImportCandidate] = [
            .init(title: "洗濯", point: 10, isAlreadyRegistered: true),
            .init(title: "掃除", point: 20, isAlreadyRegistered: false),
            .init(title: "料理", point: 30, isAlreadyRegistered: false),
        ]
        #expect(fixture.viewModel.candidates == expected)
        #expect(fixture.viewModel.checkedTitles == ["洗濯"])
        #expect(fixture.viewModel.state == .init())
    }

    @Test("候補を押すと、その候補を選ぶ")
    func candidateSelected() {
        // Arrange

        let fixture = ImportFixture()

        // Act

        fixture.viewModel.send(.candidateTapped(title: "掃除"))

        // Assert

        #expect(fixture.viewModel.state == .init(selection: .init(selectedTitles: ["掃除"])))
    }

    @Test("選んだ候補をもう一度押すと、選ぶのをやめる")
    func candidateDeselected() {
        // Arrange

        let fixture = ImportFixture()
        fixture.viewModel.send(.candidateTapped(title: "掃除"))

        // Act

        fixture.viewModel.send(.candidateTapped(title: "掃除"))

        // Assert

        #expect(fixture.viewModel.state == .init())
    }

    @Test("無料プランで残りの件数を超えて選ぼうとすると、上限の案内を出して記録する")
    func candidateAtLimit() {
        // Arrange

        let items = (0 ..< 9).map { index in
            FrequentHouseworkItem(
                id: "item\(index)",
                title: "家事\(index)",
                point: 10,
                categoryId: nil,
                sortOrder: index,
                createdAt: frequentTestCreatedAt,
                updatedAt: frequentTestCreatedAt,
                memo: nil
            )
        }
        let fixture = ImportFixture(context: .init(items: items, customCategories: []))
        fixture.viewModel.send(.candidateTapped(title: "掃除"))

        // Act

        fixture.viewModel.send(.candidateTapped(title: "料理"))

        // Assert

        let expected = FrequentHouseworkImportViewModel.State(
            selection: .init(selectedTitles: ["掃除"]),
            isPresentedLimitAlert: true
        )
        #expect(fixture.viewModel.state == expected)
        #expect(fixture.analyticsEvents.value == [.frequentHousework(.limitReached(step: .management))])
    }

    @Test("登録済みの候補は、押しても選ぶのをやめない")
    func registeredCandidateTapped() {
        // Arrange

        let fixture = ImportFixture()

        // Act

        fixture.viewModel.send(.candidateTapped(title: "洗濯"))

        // Assert

        #expect(fixture.viewModel.state == .init())
    }

}

// MARK: - 取り込む

extension FrequentHouseworkImportViewModelTest.ImportCase {

    @Test("選んだ候補をカテゴリ無しで取り込み、取り込んだことを返して閉じる")
    func importSelected() async {
        // Arrange

        let fixture = ImportFixture()
        fixture.viewModel.send(.candidateTapped(title: "掃除"))

        // Act

        fixture.viewModel.send(.importTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expectedItem = FrequentHouseworkItem(
            id: "new-id",
            title: "掃除",
            point: 20,
            categoryId: nil,
            sortOrder: 0,
            createdAt: frequentTestNow,
            updatedAt: frequentTestNow,
            memo: nil
        )
        #expect(await fixture.backend.upsertedItems == [[expectedItem]])
        #expect(fixture.outcomes.value == [.imported])
        #expect(fixture.viewModel.isClosed == true)
    }

    @Test("何も選んでいなければ、取り込まない")
    func importWithoutSelection() async {
        // Arrange

        let fixture = ImportFixture()

        // Act

        fixture.viewModel.send(.importTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(await fixture.backend.upsertedItems == [])
        #expect(fixture.outcomes.value == [])
    }

    @Test("取り込みに失敗すると、選んだままエラーを出し、閉じない")
    func importFails() async {
        // Arrange

        let fixture = ImportFixture()
        await fixture.backend.setWriteError(DomainError.noNetwork)
        fixture.viewModel.send(.candidateTapped(title: "掃除"))

        // Act

        fixture.viewModel.send(.importTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expected = FrequentHouseworkImportViewModel.State(
            selection: .init(selectedTitles: ["掃除"]),
            error: .noNetwork
        )
        #expect(fixture.viewModel.state == expected)
        #expect(fixture.outcomes.value == [])
    }

    @Test("閉じるボタンを押すと、キャンセルを返して閉じる")
    func closeTapped() {
        // Arrange

        let fixture = ImportFixture()

        // Act

        fixture.viewModel.send(.closeTapped)

        // Assert

        #expect(fixture.outcomes.value == [.cancelled])
        #expect(fixture.viewModel.isClosed == true)
    }

}
