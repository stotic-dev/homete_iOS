//
//  FrequentHouseworkManagementViewModelTest+List.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

// MARK: - 一覧の操作

extension FrequentHouseworkManagementViewModelTest.ListCase {

    @Test("家事をスワイプで削除すると、その家事を消す")
    func deleteTapped() async {
        // Arrange

        let fixture = ManagementFixture()

        // Act

        fixture.viewModel.send(.deleteTapped(id: "laundry"))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(await fixture.backend.deletedItemIds == ["laundry"])
        #expect(fixture.viewModel.state == .init())
    }

    @Test("削除に失敗すると、エラーを出す")
    func deleteFails() async {
        // Arrange

        let fixture = ManagementFixture()
        await fixture.backend.setWriteError(DomainError.noNetwork)

        // Act

        fixture.viewModel.send(.deleteTapped(id: "laundry"))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(fixture.viewModel.state == .init(error: .noNetwork))
    }

    @Test("カテゴリの中で並べ替えると、並び順が変わった家事だけを書き込む")
    func itemsMoved() async {
        // Arrange

        let fixture = ManagementFixture()

        // Act

        fixture.viewModel.send(.itemsMoved(orderedIds: ["folding", "laundry"]))
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expected = [
            FrequentHouseworkItem(
                id: "folding",
                title: "洗濯物をたたむ",
                point: 20,
                categoryId: "preset.laundry",
                sortOrder: 0,
                createdAt: frequentTestCreatedAt,
                updatedAt: frequentTestCreatedAt,
                memo: nil
            ),
            FrequentHouseworkItem(
                id: "laundry",
                title: "洗濯",
                point: 10,
                categoryId: "preset.laundry",
                sortOrder: 1,
                createdAt: frequentTestCreatedAt,
                updatedAt: frequentTestCreatedAt,
                memo: nil
            ),
        ]
        #expect(await fixture.backend.upsertedItems == [expected])
    }

    @Test("読み込みに失敗した画面で「再読み込み」を押すと、購読を始め直す")
    func retryTapped() async {
        // Arrange

        let fixture = ManagementFixture(context: .init(), loadState: .failed(.other))

        // Act

        fixture.viewModel.send(.retryTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(
            await fixture.backend.startedListenerKeys == [
                "frequentHouseworksListener",
                "frequentHouseworkCategoriesListener",
            ]
        )
        #expect(fixture.viewModel.loadState == .loading)
    }

}

// MARK: - 画面・シートの出し入れ

extension FrequentHouseworkManagementViewModelTest.PresentationCase {

    @Test("「カテゴリを管理」を押すと、カテゴリ管理を開く")
    func categoryOpened() {
        // Arrange

        let fixture = ManagementFixture()

        // Act

        fixture.viewModel.send(.manageCategoriesTapped)

        // Assert

        #expect(fixture.viewModel.category?.state == .init())
    }

    @Test("カテゴリ管理から戻ると、カテゴリ管理を閉じる")
    func categoryClosed() {
        // Arrange

        let fixture = ManagementFixture()
        fixture.viewModel.send(.manageCategoriesTapped)

        // Act

        fixture.viewModel.send(.categoryDismissed)

        // Assert

        #expect(fixture.viewModel.category == nil)
    }

    @Test("テンプレートに家事があれば、取り込みのシートを出し、取り込み終えると閉じる")
    func importPresentsAndFinishes() async {
        // Arrange

        let fixture = ManagementFixture()
        fixture.viewModel.send(.importTapped)
        let importer = fixture.viewModel.importer
        importer?.send(.candidateTapped(title: "掃除"))

        // Act

        importer?.send(.importTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(fixture.viewModel.importer == nil)
        #expect(importer?.isClosed == true)
    }

    @Test("テンプレートに家事が無ければ、取り込みのシートを出さない")
    func importTappedWithoutTemplate() {
        // Arrange

        let fixture = ManagementFixture(templateDays: [.init(dayOfWeek: .monday, items: [])])

        // Act

        fixture.viewModel.send(.importTapped)

        // Assert

        #expect(fixture.viewModel.canImportFromTemplate == false)
        #expect(fixture.viewModel.importer == nil)
    }

    @Test("取り込みのシートを下へスワイプして閉じると、シートのViewModelを閉じる")
    func importDismissed() {
        // Arrange

        let fixture = ManagementFixture()
        fixture.viewModel.send(.importTapped)
        let importer = fixture.viewModel.importer

        // Act

        fixture.viewModel.send(.importDismissed)

        // Assert

        #expect(fixture.viewModel.importer == nil)
        #expect(importer?.isClosed == true)
    }

    @Test("閉じるボタンを押すと、画面を閉じる")
    func closeTapped() {
        // Arrange

        let fixture = ManagementFixture()

        // Act

        fixture.viewModel.send(.closeTapped)

        // Assert

        #expect(fixture.viewModel.state == .init(isDismissed: true))
    }

    @Test("無料プランでは、登録件数と上限を出す")
    func limitStatusForFree() {
        // Act

        let fixture = ManagementFixture()

        // Assert

        #expect(fixture.viewModel.limitStatus == .init(count: 2, limit: 10, isReached: false))
    }

}
