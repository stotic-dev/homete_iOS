//
//  FrequentHouseworkCategoryViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

enum FrequentHouseworkCategoryViewModelTest {

    @MainActor struct NameCase {}
    @MainActor struct DeleteCase {}

}

// MARK: - 組み立て

@MainActor
private struct CategoryFixture {

    let backend = FakeFrequentHouseworkBackend()
    let tasks = TaskTracker()
    let viewModel: FrequentHouseworkCategoryViewModel

    init(loadState: ListenerLoadState = .loaded) {
        viewModel = .init(
            store: makeFrequentTestStore(backend: backend, loadState: loadState),
            cohabitantId: frequentTestCohabitantId,
            tasks: tasks
        )
    }

}

// MARK: - 追加・名前の変更

extension FrequentHouseworkCategoryViewModelTest.NameCase {

    @Test("「カテゴリを追加」を押すと、空の名前で追加のアラートを出す")
    func addTapped() {
        // Arrange

        let fixture = CategoryFixture()

        // Act

        fixture.viewModel.send(.addTapped)

        // Assert

        #expect(fixture.viewModel.state == .init(editTarget: .create, editingName: ""))
    }

    @Test("カテゴリを押すと、今の名前で名前の変更のアラートを出す")
    func categoryTapped() {
        // Arrange

        let fixture = CategoryFixture()

        // Act

        fixture.viewModel.send(.categoryTapped(id: "car"))

        // Assert

        #expect(fixture.viewModel.state == .init(editTarget: .rename(frequentTestCar), editingName: "車"))
    }

    @Test("追加のアラートで名前を決定すると、アラートを閉じてカテゴリを末尾に書き込む")
    func nameConfirmedForCreate() async {
        // Arrange

        let fixture = CategoryFixture()
        fixture.viewModel.send(.addTapped)
        fixture.viewModel.send(.nameChanged("ベランダ"))

        // Act

        fixture.viewModel.send(.nameConfirmed(.create))
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expectedCategory = FrequentHouseworkCustomCategory(
            id: "new-id",
            name: "ベランダ",
            sortOrder: 2,
            createdAt: frequentTestNow
        )
        #expect(await fixture.backend.upsertedCategories == [[expectedCategory]])
        #expect(fixture.viewModel.state == .init(editingName: "ベランダ"))
    }

    @Test("アラートが閉じたことが先に届いても、押した対象の名前を変える")
    func nameConfirmedAfterDismissed() async {
        // Arrange

        let fixture = CategoryFixture()
        fixture.viewModel.send(.categoryTapped(id: "car"))
        fixture.viewModel.send(.nameChanged("自転車"))
        fixture.viewModel.send(.nameAlertDismissed)

        // Act

        fixture.viewModel.send(.nameConfirmed(.rename(frequentTestCar)))
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expectedCategory = FrequentHouseworkCustomCategory(
            id: "car",
            name: "自転車",
            sortOrder: 1,
            createdAt: frequentTestCreatedAt
        )
        #expect(await fixture.backend.upsertedCategories == [[expectedCategory]])
    }

    @Test("ほかのカテゴリと同じ名前は、決定しても書き込まない")
    func nameConfirmedWithDuplicatedName() async {
        // Arrange

        let fixture = CategoryFixture()
        fixture.viewModel.send(.addTapped)
        fixture.viewModel.send(.nameChanged("庭"))

        // Act

        let validation = fixture.viewModel.nameValidation
        fixture.viewModel.send(.nameConfirmed(.create))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(validation == .duplicatedName)
        #expect(await fixture.backend.upsertedCategories == [])
    }

    @Test("読み込む前は、決定しても書き込まない")
    func nameConfirmedBeforeLoaded() async {
        // Arrange

        let fixture = CategoryFixture(loadState: .loading)
        fixture.viewModel.send(.addTapped)
        fixture.viewModel.send(.nameChanged("ベランダ"))

        // Act

        fixture.viewModel.send(.nameConfirmed(.create))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(await fixture.backend.upsertedCategories == [])
    }

    @Test("書き込みに失敗すると、エラーを出す")
    func nameConfirmedFails() async {
        // Arrange

        let fixture = CategoryFixture()
        await fixture.backend.setWriteError(DomainError.noNetwork)
        fixture.viewModel.send(.addTapped)
        fixture.viewModel.send(.nameChanged("ベランダ"))

        // Act

        fixture.viewModel.send(.nameConfirmed(.create))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(fixture.viewModel.state == .init(editingName: "ベランダ", error: .noNetwork))
    }

}

// MARK: - 削除・並べ替え

extension FrequentHouseworkCategoryViewModelTest.DeleteCase {

    @Test("スワイプで削除しようとすると確認を出し、「削除」でカテゴリを消す")
    func deleteConfirmed() async {
        // Arrange

        let fixture = CategoryFixture()
        fixture.viewModel.send(.deleteTapped(id: "garden"))
        let confirming = fixture.viewModel.state

        // Act

        fixture.viewModel.send(.deleteConfirmed(frequentTestGarden))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(confirming == .init(deleteTarget: frequentTestGarden))
        #expect(fixture.viewModel.state == .init())
        #expect(await fixture.backend.deletedCategoryIds == ["garden"])
    }

    @Test("削除の確認を閉じると、何も消さない")
    func deleteAlertDismissed() async {
        // Arrange

        let fixture = CategoryFixture()
        fixture.viewModel.send(.deleteTapped(id: "garden"))

        // Act

        fixture.viewModel.send(.deleteAlertDismissed)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(fixture.viewModel.state == .init())
        #expect(await fixture.backend.deletedCategoryIds == [])
    }

    @Test("並べ替えると、並び順が変わったカテゴリだけを書き込む")
    func categoriesMoved() async {
        // Arrange

        let fixture = CategoryFixture()

        // Act

        fixture.viewModel.send(.categoriesMoved(orderedIds: ["car", "garden"]))
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expected: [FrequentHouseworkCustomCategory] = [
            .init(id: "car", name: "車", sortOrder: 0, createdAt: frequentTestCreatedAt),
            .init(id: "garden", name: "庭", sortOrder: 1, createdAt: frequentTestCreatedAt),
        ]
        #expect(await fixture.backend.upsertedCategories == [expected])
    }

    @Test("削除に失敗すると、エラーを出す")
    func deleteFails() async {
        // Arrange

        let fixture = CategoryFixture()
        await fixture.backend.setWriteError(DomainError.noNetwork)

        // Act

        fixture.viewModel.send(.deleteConfirmed(frequentTestGarden))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(fixture.viewModel.state == .init(error: .noNetwork))
    }

}
