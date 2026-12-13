//
//  HouseworkTemplateViewModelEditingTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

enum HouseworkTemplateViewModelEditingTest {

    @MainActor struct NavigationCase {}
    @MainActor struct DetailCase {}
    @MainActor struct EditingCase {}

}

// MARK: - 追加・編集モーダル

extension HouseworkTemplateViewModelEditingTest.NavigationCase {

    @Test("「家事を追加」を押すと、注入したIDで追加のモーダルを出す")
    func addTappedPresentsItemEdit() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture(ids: ["new-item"])
        await fixture.appear()

        // Act

        fixture.viewModel.send(.addTapped)

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .create,
            input: .init(itemId: .init(id: "new-item"), title: "", point: nil, recurrence: .init(kind: .weekly)),
            isPremium: false
        )
        #expect(fixture.viewModel.itemEdit?.state == expected)
    }

    @Test("追加のモーダルで確定すると、閉じて、選んだ曜日に家事を足す")
    func addConfirmedAddsItem() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture(ids: ["new-item"])
        await fixture.appear()
        fixture.viewModel.send(.addTapped)
        let itemEdit = fixture.viewModel.itemEdit
        itemEdit?.send(.titleChanged("料理"))
        itemEdit?.send(.pointChanged(30))
        itemEdit?.send(.recurrenceChanged(.init(kind: .weekly, weekdays: [.friday])))

        // Act

        itemEdit?.send(.confirmTapped)

        // Assert

        let cooking = HouseworkTemplateItem(
            id: .init(id: "new-item"),
            title: "料理",
            point: 30,
            updatedAt: templateTestNow
        )
        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: HouseworkTemplateDraft(days: [
                .monday: [templateTestLaundry, templateTestCleaning],
                .thursday: [templateTestLaundry],
                .friday: [cooking],
            ])
        )
        #expect(fixture.viewModel.state == expected)
        #expect(fixture.viewModel.itemEdit == nil)
    }

    @Test("一覧で「編集」を押すと、家事の内容と繰り返し方を編集前にしてモーダルを出す")
    func editTappedPresentsItemEdit() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()

        // Act

        fixture.viewModel.send(.editTapped(templateTestLaundry.id))

        // Assert

        let before = TemplateItemEditInput(
            itemId: templateTestLaundry.id,
            title: "洗濯",
            point: 10,
            recurrence: .init(kind: .weekly, weekdays: [.monday, .thursday])
        )
        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .edit(before: before),
            input: before,
            isPremium: false
        )
        #expect(fixture.viewModel.itemEdit?.state == expected)
    }

    @Test("編集のモーダルで確定すると、家事を置き換えて、選んだ曜日に登録し直す")
    func editConfirmedReplacesItem() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.editTapped(templateTestLaundry.id))
        let itemEdit = fixture.viewModel.itemEdit
        itemEdit?.send(.titleChanged("洗濯物をたたむ"))

        // Act

        itemEdit?.send(.confirmTapped)

        // Assert

        let edited = HouseworkTemplateItem(
            id: templateTestLaundry.id,
            title: "洗濯物をたたむ",
            point: 10,
            updatedAt: templateTestNow
        )
        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: HouseworkTemplateDraft(days: [.monday: [templateTestCleaning, edited], .thursday: [edited]])
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("モーダルを下へスワイプして閉じると、モーダルのViewModelを閉じて外す")
    func itemEditDismissed() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture(ids: ["new-item"])
        await fixture.appear()
        fixture.viewModel.send(.addTapped)
        let itemEdit = fixture.viewModel.itemEdit

        // Act

        fixture.viewModel.send(.itemEditDismissed)

        // Assert

        #expect(fixture.viewModel.itemEdit == nil)
        #expect(itemEdit?.isClosed == true)
    }

}

// MARK: - 詳細

extension HouseworkTemplateViewModelEditingTest.DetailCase {

    @Test("家事を押すと、家事と繰り返し方を詳細に出す")
    func itemTappedPresentsDetail() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()

        // Act

        fixture.viewModel.send(.itemTapped(templateTestLaundry.id))

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: templateTestInitialDraft,
            detailItemId: templateTestLaundry.id
        )
        #expect(fixture.viewModel.state == expected)
        let expectedDetail = HouseworkTemplateViewModel.Detail(
            item: templateTestLaundry,
            recurrence: .weekly([.monday, .thursday])
        )
        #expect(fixture.viewModel.state.detail == expectedDetail)
    }

    @Test("詳細から戻ると、詳細を閉じる")
    func detailDismissed() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.itemTapped(templateTestLaundry.id))

        // Act

        fixture.viewModel.send(.detailDismissed)

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: templateTestInitialDraft
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("詳細から編集して確定すると、下書きを置き換え、詳細に編集後の内容と繰り返し方を出す")
    func detailEditConfirmed() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.itemTapped(templateTestLaundry.id))
        fixture.viewModel.send(.detailEditTapped)
        let itemEdit = fixture.viewModel.itemEdit
        itemEdit?.send(.titleChanged("洗濯物をたたむ"))
        itemEdit?.send(.recurrenceChanged(.init(kind: .weekly, weekdays: [.monday])))

        // Act

        itemEdit?.send(.confirmTapped)

        // Assert

        let edited = HouseworkTemplateItem(
            id: templateTestLaundry.id,
            title: "洗濯物をたたむ",
            point: 10,
            updatedAt: templateTestNow
        )
        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: HouseworkTemplateDraft(days: [.monday: [templateTestCleaning, edited], .thursday: []]),
            detailItemId: templateTestLaundry.id
        )
        #expect(fixture.viewModel.state == expected)
        #expect(fixture.viewModel.state.detail == .init(item: edited, recurrence: .weekly([.monday])))
    }

    @Test("詳細から編集してメモを書いて確定すると、詳細にメモを出す")
    func detailEditKeepsMemo() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.itemTapped(templateTestLaundry.id))
        fixture.viewModel.send(.detailEditTapped)
        let itemEdit = fixture.viewModel.itemEdit
        itemEdit?.send(.memoTapped)
        itemEdit?.memoEdit?.send(.textChanged("柔軟剤は少なめ"))
        itemEdit?.memoEdit?.send(.saveTapped)

        // Act

        itemEdit?.send(.confirmTapped)

        // Assert

        let edited = HouseworkTemplateItem(
            id: templateTestLaundry.id,
            title: "洗濯",
            point: 10,
            updatedAt: templateTestNow,
            memo: .init(text: "柔軟剤は少なめ", checklist: [])
        )
        #expect(fixture.viewModel.state.detail == .init(item: edited, recurrence: .weekly([.monday, .thursday])))
    }

    @Test("詳細で削除すると、家事ごと消して詳細を閉じる")
    func detailDeleteTapped() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.itemTapped(templateTestLaundry.id))

        // Act

        fixture.viewModel.send(.detailDeleteTapped)

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: HouseworkTemplateDraft(days: [.monday: [templateTestCleaning], .thursday: []])
        )
        #expect(fixture.viewModel.state == expected)
    }

}

// MARK: - 下書きの編集

extension HouseworkTemplateViewModelEditingTest.EditingCase {

    @Test("曜日を指定して削除すると、その曜日からだけ外す")
    func deleteFromDay() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()

        // Act

        fixture.viewModel.send(.deleteTapped(templateTestLaundry.id, day: .thursday))

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: HouseworkTemplateDraft(days: [
                .monday: [templateTestLaundry, templateTestCleaning],
                .thursday: [],
            ])
        )
        #expect(fixture.viewModel.state == expected)
        #expect(fixture.viewModel.content == .editing(hasUnsavedChanges: true))
    }

    @Test("家事を別の曜日へドラッグすると、その曜日にも今の日時で登録する")
    func itemDropped() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        let droppedAt = templateTestNow.addingTimeInterval(60)
        fixture.now.value = droppedAt

        // Act

        fixture.viewModel.send(.itemDropped(templateTestCleaning.id, day: .friday))

        // Assert

        let droppedCleaning = HouseworkTemplateItem(
            id: templateTestCleaning.id,
            title: "掃除",
            point: 20,
            updatedAt: droppedAt
        )
        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: HouseworkTemplateDraft(days: [
                .monday: [templateTestLaundry, templateTestCleaning],
                .thursday: [templateTestLaundry],
                .friday: [droppedCleaning],
            ])
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("「元に戻す」を押すと、戻すかの確認を出す")
    func resetTappedAsksConfirmation() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.deleteTapped(templateTestLaundry.id, day: .thursday))

        // Act

        fixture.viewModel.send(.resetTapped)

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: HouseworkTemplateDraft(days: [
                .monday: [templateTestLaundry, templateTestCleaning],
                .thursday: [],
            ]),
            isPresentedResetConfirm: true
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("戻すかの確認で戻すと、編集中の内容を比較元に戻す")
    func resetConfirmed() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.deleteTapped(templateTestLaundry.id, day: .thursday))
        fixture.viewModel.send(.resetTapped)

        // Act

        fixture.viewModel.send(.resetConfirmed)

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: templateTestInitialDraft
        )
        #expect(fixture.viewModel.state == expected)
    }

}
