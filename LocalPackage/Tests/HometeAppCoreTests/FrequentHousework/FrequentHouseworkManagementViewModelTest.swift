//
//  FrequentHouseworkManagementViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

enum FrequentHouseworkManagementViewModelTest {

    @MainActor struct AddCase {}
    @MainActor struct EditCase {}
    @MainActor struct ListCase {}
    @MainActor struct PresentationCase {}

}

// MARK: - 組み立て

/// 管理画面のテストの組み立て（`+List`のテストでも使う）
@MainActor
struct ManagementFixture {

    let backend = FakeFrequentHouseworkBackend()
    let analyticsEvents = TestBox<[AnalyticsEvent]>(value: [])
    let tasks = TaskTracker()
    let viewModel: FrequentHouseworkManagementViewModel

    init(
        context: FrequentHouseworkContext = frequentTestContext,
        loadState: ListenerLoadState = .loaded,
        isPremium: Bool = false,
        templateDays: [HouseworkTemplateDay] = frequentTestTemplateDays
    ) {
        let store = makeFrequentTestStore(
            backend: backend,
            context: context,
            loadState: loadState,
            analyticsEvents: analyticsEvents
        )
        viewModel = .init(
            context: .init(cohabitantId: frequentTestCohabitantId, isPremium: isPremium, templateDays: templateDays),
            store: store,
            makeMemoItemId: { "memo-item" },
            tasks: tasks
        )
    }

}

// MARK: - 追加

extension FrequentHouseworkManagementViewModelTest.AddCase {

    @Test("読み込み済みで上限に達していなければ、「追加」で何も入力していない追加のモーダルを出す")
    func addTappedPresentsCreate() {
        // Arrange

        let fixture = ManagementFixture()

        // Act

        fixture.viewModel.send(.addTapped)

        // Assert

        #expect(fixture.viewModel.edit?.state == .init(target: .create, input: .initial, isPremium: false))
        #expect(fixture.viewModel.state == .init())
    }

    @Test("読み込む前は、「追加」を押してもモーダルを出さない")
    func addTappedBeforeLoaded() {
        // Arrange

        let fixture = ManagementFixture(context: .init(), loadState: .loading)

        // Act

        fixture.viewModel.send(.addTapped)

        // Assert

        #expect(fixture.viewModel.edit == nil)
        #expect(fixture.viewModel.state == .init())
    }

    @Test("無料プランで上限に達していれば、「追加」で上限の案内を出して記録し、モーダルは出さない")
    func addTappedAtLimit() {
        // Arrange

        let fixture = ManagementFixture(context: frequentTestFullContext)

        // Act

        fixture.viewModel.send(.addTapped)

        // Assert

        #expect(fixture.viewModel.edit == nil)
        #expect(fixture.viewModel.state == .init(isPresentedLimitAlert: true))
        #expect(fixture.analyticsEvents.value == [.frequentHousework(.limitReached(step: .management))])
    }

    @Test("上限の案内で「プレミアムプランを見る」を押すと、案内を閉じてペイウォールを出す")
    func upgradeTappedFromLimitAlert() {
        // Arrange

        let fixture = ManagementFixture(context: frequentTestFullContext)
        fixture.viewModel.send(.addTapped)

        // Act

        fixture.viewModel.send(.upgradeTapped)

        // Assert

        #expect(fixture.viewModel.state == .init(isPresentedPaywall: true))
    }

    @Test("追加のモーダルで確定すると、モーダルを閉じて、入力した家事を「その他」の末尾に書き込む")
    func confirmCreate() async {
        // Arrange

        let fixture = ManagementFixture()
        fixture.viewModel.send(.addTapped)
        let edit = fixture.viewModel.edit
        edit?.send(.titleChanged("掃除"))
        edit?.send(.pointChanged(30))

        // Act

        edit?.send(.confirmTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(fixture.viewModel.edit == nil)
        #expect(edit?.isClosed == true)
        #expect(fixture.viewModel.state == .init())
        let expectedItem = FrequentHouseworkItem(
            id: "new-id",
            title: "掃除",
            point: 30,
            categoryId: nil,
            sortOrder: 0,
            createdAt: frequentTestNow,
            updatedAt: frequentTestNow,
            memo: nil
        )
        #expect(await fixture.backend.upsertedItems == [[expectedItem]])
    }

    @Test("書き込みに失敗すると、エラーを出す")
    func confirmCreateFails() async {
        // Arrange

        let fixture = ManagementFixture()
        await fixture.backend.setWriteError(DomainError.noNetwork)
        fixture.viewModel.send(.addTapped)
        fixture.viewModel.edit?.send(.titleChanged("掃除"))

        // Act

        fixture.viewModel.edit?.send(.confirmTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(fixture.viewModel.state == .init(error: .noNetwork))
    }

}

// MARK: - 編集

extension FrequentHouseworkManagementViewModelTest.EditCase {

    @Test("家事を押すと、その家事の内容を入力にした編集のモーダルを出す")
    func itemTapped() {
        // Arrange

        let fixture = ManagementFixture()

        // Act

        fixture.viewModel.send(.itemTapped(id: "folding"))

        // Assert

        let expected = FrequentHouseworkEditViewModel.State(
            target: .edit(frequentTestFolding),
            input: .init(title: "洗濯物をたたむ", point: 20, categoryId: "preset.laundry"),
            isPremium: false
        )
        #expect(fixture.viewModel.edit?.state == expected)
    }

    @Test("編集のモーダルで確定すると、編集した家事を書き込む")
    func confirmEdit() async {
        // Arrange

        let fixture = ManagementFixture()
        fixture.viewModel.send(.itemTapped(id: "laundry"))
        fixture.viewModel.edit?.send(.pointChanged(40))

        // Act

        fixture.viewModel.edit?.send(.confirmTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expectedItem = FrequentHouseworkItem(
            id: "laundry",
            title: "洗濯",
            point: 40,
            categoryId: "preset.laundry",
            sortOrder: 0,
            createdAt: frequentTestCreatedAt,
            updatedAt: frequentTestNow,
            memo: nil
        )
        #expect(await fixture.backend.upsertedItems == [[expectedItem]])
        #expect(fixture.viewModel.edit == nil)
    }

    @Test("モーダルを下へスワイプして閉じると、モーダルのViewModelを閉じる")
    func editDismissed() {
        // Arrange

        let fixture = ManagementFixture()
        fixture.viewModel.send(.itemTapped(id: "laundry"))
        let edit = fixture.viewModel.edit

        // Act

        fixture.viewModel.send(.editDismissed)

        // Assert

        #expect(fixture.viewModel.edit == nil)
        #expect(edit?.isClosed == true)
    }

    @Test("スワイプで閉じた後のモーダルで確定を押しても、何も書き込まない")
    func confirmAfterEditDismissed() async {
        // Arrange

        let fixture = ManagementFixture()
        fixture.viewModel.send(.itemTapped(id: "laundry"))
        let edit = fixture.viewModel.edit
        fixture.viewModel.send(.editDismissed)

        // Act

        edit?.send(.confirmTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(await fixture.backend.upsertedItems == [])
    }

    @Test("モーダルを出している間にプランが変わると、モーダルにも伝える")
    func contextChangedForwardsPlan() {
        // Arrange

        let fixture = ManagementFixture()
        fixture.viewModel.send(.addTapped)

        // Act

        fixture.viewModel.send(.contextChanged(.init(
            cohabitantId: frequentTestCohabitantId,
            isPremium: true,
            templateDays: frequentTestTemplateDays
        )))

        // Assert

        #expect(fixture.viewModel.edit?.state == .init(target: .create, input: .initial, isPremium: true))
        #expect(fixture.viewModel.limitStatus == nil)
    }

}
