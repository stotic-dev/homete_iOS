//
//  FrequentHouseworkEditViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

enum FrequentHouseworkEditViewModelTest {

    @MainActor struct InputCase {}
    @MainActor struct ConfirmCase {}
    @MainActor struct CategoryCase {}
    @MainActor struct MemoCase {}

}

// MARK: - 組み立て

@MainActor
private struct EditFixture {

    let backend = FakeFrequentHouseworkBackend()
    let tasks = TaskTracker()
    let outcomes = TestBox<[FrequentHouseworkEditViewModel.Outcome]>(value: [])
    let viewModel: FrequentHouseworkEditViewModel

    init(target: FrequentHouseworkEditTarget, loadState: ListenerLoadState = .loaded) {
        let outcomes = outcomes
        viewModel = .init(
            target: target,
            isPremium: false,
            store: makeFrequentTestStore(backend: backend, loadState: loadState),
            cohabitantId: frequentTestCohabitantId,
            makeMemoItemId: { "memo-item" },
            tasks: tasks,
            onFinish: { outcomes.value.append($0) }
        )
    }

}

// MARK: - 入力

extension FrequentHouseworkEditViewModelTest.InputCase {

    @Test("名前を入力すると、名前だけが変わる")
    func titleChanged() {
        // Arrange

        let fixture = EditFixture(target: .create)

        // Act

        fixture.viewModel.send(.titleChanged("掃除"))

        // Assert

        let expected = FrequentHouseworkEditViewModel.State(
            target: .create,
            input: .init(title: "掃除", point: 10, categoryId: nil),
            isPremium: false
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("ポイントを選ぶと、ポイントだけが変わる")
    func pointChanged() {
        // Arrange

        let fixture = EditFixture(target: .create)

        // Act

        fixture.viewModel.send(.pointChanged(30))

        // Assert

        let expected = FrequentHouseworkEditViewModel.State(
            target: .create,
            input: .init(title: "", point: 30, categoryId: nil),
            isPremium: false
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("カテゴリを選ぶと、カテゴリだけが変わる")
    func categorySelected() {
        // Arrange

        let fixture = EditFixture(target: .create)

        // Act

        fixture.viewModel.send(.categorySelected("garden"))

        // Assert

        let expected = FrequentHouseworkEditViewModel.State(
            target: .create,
            input: .init(title: "", point: 10, categoryId: "garden"),
            isPremium: false
        )
        #expect(fixture.viewModel.state == expected)
    }

}

// MARK: - 確定・閉じる

extension FrequentHouseworkEditViewModelTest.ConfirmCase {

    @Test("名前が空のときは、確定を押しても結果を返さない")
    func confirmWithEmptyTitle() {
        // Arrange

        let fixture = EditFixture(target: .create)

        // Act

        fixture.viewModel.send(.confirmTapped)

        // Assert

        #expect(fixture.viewModel.canConfirm == false)
        #expect(fixture.outcomes.value == [])
        #expect(fixture.viewModel.isClosed == false)
    }

    @Test("ほかの家事と同じ名前のときは、確定を押しても結果を返さない")
    func confirmWithDuplicatedTitle() {
        // Arrange

        let fixture = EditFixture(target: .create)
        fixture.viewModel.send(.titleChanged(" 洗濯 "))

        // Act

        fixture.viewModel.send(.confirmTapped)

        // Assert

        #expect(fixture.outcomes.value == [])
    }

    @Test("編集では自分の名前のままでも確定でき、確定した入力を返して閉じる")
    func confirmEdit() {
        // Arrange

        let fixture = EditFixture(target: .edit(frequentTestLaundry))

        // Act

        fixture.viewModel.send(.confirmTapped)

        // Assert

        let expectedInput = FrequentHouseworkEditInput(title: "洗濯", point: 10, categoryId: "preset.laundry")
        #expect(fixture.outcomes.value == [.confirmed(expectedInput)])
        #expect(fixture.viewModel.isClosed == true)
    }

    @Test("確定して閉じた後にもう一度確定を押しても、結果をもう返さない")
    func confirmAfterClosed() {
        // Arrange

        let fixture = EditFixture(target: .edit(frequentTestLaundry))
        fixture.viewModel.send(.confirmTapped)

        // Act

        fixture.viewModel.send(.confirmTapped)

        // Assert

        let expectedInput = FrequentHouseworkEditInput(title: "洗濯", point: 10, categoryId: "preset.laundry")
        #expect(fixture.outcomes.value == [.confirmed(expectedInput)])
    }

    @Test("閉じるボタンを押すと、キャンセルを返して閉じる")
    func closeTapped() {
        // Arrange

        let fixture = EditFixture(target: .create)

        // Act

        fixture.viewModel.send(.closeTapped)

        // Assert

        #expect(fixture.outcomes.value == [.cancelled])
        #expect(fixture.viewModel.isClosed == true)
    }

}

// MARK: - 新しいカテゴリ

extension FrequentHouseworkEditViewModelTest.CategoryCase {

    @Test("新しいカテゴリの名前を決定すると、カテゴリを書き込み、選択肢に足して選ぶ")
    func newCategoryConfirmed() async {
        // Arrange

        let fixture = EditFixture(target: .create)

        // Act

        fixture.viewModel.send(.newCategoryConfirmed(name: "ベランダ"))
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expectedCategory = FrequentHouseworkCustomCategory(
            id: "new-id",
            name: "ベランダ",
            sortOrder: 2,
            createdAt: frequentTestNow
        )
        let expected = FrequentHouseworkEditViewModel.State(
            target: .create,
            input: .init(title: "", point: 10, categoryId: "new-id"),
            addedCategories: [expectedCategory],
            isPremium: false
        )
        #expect(fixture.viewModel.state == expected)
        #expect(await fixture.backend.upsertedCategories == [[expectedCategory]])
        #expect(fixture.viewModel.editingContext.customCategories == [
            frequentTestGarden,
            frequentTestCar,
            expectedCategory,
        ])
    }

    @Test("ほかのカテゴリと同じ名前は、書き込まない")
    func newCategoryWithDuplicatedName() async {
        // Arrange

        let fixture = EditFixture(target: .create)

        // Act

        fixture.viewModel.send(.newCategoryConfirmed(name: "庭"))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(fixture.viewModel.state == .init(target: .create, input: .initial, isPremium: false))
        #expect(await fixture.backend.upsertedCategories == [])
    }

    @Test("読み込む前は、カテゴリを書き込まない")
    func newCategoryBeforeLoaded() async {
        // Arrange

        let fixture = EditFixture(target: .create, loadState: .loading)

        // Act

        fixture.viewModel.send(.newCategoryConfirmed(name: "ベランダ"))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(await fixture.backend.upsertedCategories == [])
    }

    @Test("カテゴリの書き込みに失敗すると、モーダルにエラーを出す")
    func newCategoryFails() async {
        // Arrange

        let fixture = EditFixture(target: .create)
        await fixture.backend.setWriteError(DomainError.noNetwork)

        // Act

        fixture.viewModel.send(.newCategoryConfirmed(name: "ベランダ"))
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expected = FrequentHouseworkEditViewModel.State(
            target: .create,
            input: .initial,
            isPremium: false,
            error: .noNetwork
        )
        #expect(fixture.viewModel.state == expected)
    }

}

// MARK: - メモ

extension FrequentHouseworkEditViewModelTest.MemoCase {

    @Test("メモの編集シートで保存すると、シートを閉じて入力にメモを入れる")
    func memoSaved() {
        // Arrange

        let fixture = EditFixture(target: .create)
        fixture.viewModel.send(.memoTapped)
        let memoEdit = fixture.viewModel.memoEdit
        memoEdit?.send(.textChanged("柔軟剤を入れる"))

        // Act

        memoEdit?.send(.saveTapped)

        // Assert

        let expected = FrequentHouseworkEditViewModel.State(
            target: .create,
            input: .init(
                title: "",
                point: 10,
                categoryId: nil,
                memo: .init(text: "柔軟剤を入れる", checklist: [])
            ),
            isPremium: false
        )
        #expect(fixture.viewModel.state == expected)
        #expect(fixture.viewModel.memoEdit == nil)
    }

    @Test("閉じると、出しているメモの編集シートも閉じる")
    func closeClosesMemoEdit() {
        // Arrange

        let fixture = EditFixture(target: .create)
        fixture.viewModel.send(.memoTapped)
        let memoEdit = fixture.viewModel.memoEdit

        // Act

        fixture.viewModel.close()

        // Assert

        #expect(fixture.viewModel.memoEdit == nil)
        #expect(memoEdit?.isClosed == true)
    }

}
