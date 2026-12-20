//
//  HouseworkTemplateViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

// swiftlint:disable file_length

enum HouseworkTemplateViewModelTest {

    @MainActor struct LifecycleCase {}
    @MainActor struct StoreChangeCase {}
    @MainActor struct SaveCase {}
    @MainActor struct PresentationCase {}

}

// MARK: - 画面の出入り・読み直し

extension HouseworkTemplateViewModelTest.LifecycleCase {

    @Test("画面が出ると編集を始め、Storeが持つテンプレートを比較元と編集中の下書きにする")
    func appearStartsEditing() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()

        // Act

        await fixture.appear()

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: templateTestInitialDraft
        )
        #expect(fixture.viewModel.state == expected)
        #expect(fixture.viewModel.content == .editing(hasUnsavedChanges: false))
    }

    @Test("テンプレートが無ければ、編集を始めずに作成の画面を出す")
    func appearWithoutTemplate() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture(hasTemplate: false)

        // Act

        await fixture.appear()

        // Assert

        #expect(fixture.viewModel.state == HouseworkTemplateViewModel.State())
        #expect(fixture.viewModel.content == .empty)
    }

    @Test("編集を始められなければ、読み込みに失敗した画面を出す")
    func appearFailsToStartEditing() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.backend.setUpsertEditorError(DomainError.noNetwork)

        // Act

        await fixture.appear()

        // Assert

        #expect(fixture.viewModel.content == .loadFailed(.noNetwork))
    }

    @Test("読み込みに失敗した画面で再読み込みすると、編集を始め直す")
    func retryStartsEditingAgain() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.backend.setUpsertEditorError(DomainError.noNetwork)
        await fixture.appear()
        await fixture.backend.setUpsertEditorError(nil)

        // Act

        fixture.viewModel.send(.retryTapped)
        await fixture.settle()

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: templateTestInitialDraft
        )
        #expect(fixture.viewModel.state == expected)
        #expect(fixture.viewModel.content == .editing(hasUnsavedChanges: false))
    }

    @Test("画面が消えると、自分を編集者から外し、家事一覧のためのテンプレートの監視を戻す")
    func disappearStopsEditing() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()

        // Act

        fixture.viewModel.send(.disappeared)
        await fixture.settle()

        // Assert

        #expect(await fixture.backend.removedEditorIds == ["own"])
        let expectedKeys = ["houseworkTemplateDaysListener", "houseworkTemplateMonthlyItemsListener"]
        #expect(await fixture.backend.startedListenerKeys == expectedKeys)
    }

}

// MARK: - Storeから届く変化

extension HouseworkTemplateViewModelTest.StoreChangeCase {

    @Test("未保存の変更が無いときに新しいバージョンが届くと、最新のテンプレートを読み直して下書きとバージョンを進める")
    func newerVersionWithoutChanges() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        await fixture.backend.setDays([.init(dayOfWeek: .monday, items: [templateTestCleaning])])

        // Act

        fixture.backend.versionContinuation.yield(2)
        await fixture.settle()

        // Assert

        let latestDraft = HouseworkTemplateDraft(days: [.monday: [templateTestCleaning]])
        let expected = HouseworkTemplateViewModel.State(
            initialDraft: latestDraft,
            editingDraft: latestDraft,
            editorContext: .init(currentActiveEditors: [], currentTemplateVersion: 2)
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("未保存の変更があるときに新しいバージョンが届くと、編集中の内容を残して競合の確認を出し、バージョンは進めない")
    func newerVersionWithChanges() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.deleteTapped(templateTestLaundry.id, day: .thursday))
        await fixture.backend.setDays([.init(dayOfWeek: .monday, items: [templateTestCleaning])])

        // Act

        fixture.backend.versionContinuation.yield(2)
        await fixture.settle()

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: HouseworkTemplateDraft(days: [.monday: [templateTestCleaning]]),
            editingDraft: HouseworkTemplateDraft(days: [
                .monday: [templateTestLaundry, templateTestCleaning],
                .thursday: [],
            ]),
            isPresentedConflictAlert: true
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("持っているバージョンより新しくなければ、読み直さない")
    func sameVersionIgnored() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        await fixture.backend.setDays([])

        // Act

        fixture.backend.versionContinuation.yield(0)
        await fixture.settle()

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: templateTestInitialDraft
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("他のメンバーが編集を始めると、同時に編集しているメンバーに名前を出す")
    func editorsChanged() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()

        // Act

        fixture.backend.editorsContinuation.yield([partnerEditor])
        await fixture.settle()

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: templateTestInitialDraft,
            editorContext: .init(
                currentActiveEditors: [.init(id: "partner", userName: "はなこ")],
                currentTemplateVersion: 0
            )
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("一定時間たって、他のメンバーの更新が5分以上止まっていれば、同時に編集しているメンバーから外す")
    func staleEditorRemovedAfterTimeElapsed() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.backend.editorsContinuation.yield([partnerEditor])
        await fixture.settle()
        fixture.now.value = templateTestNow.addingTimeInterval(5 * 60)

        // Act

        fixture.viewModel.send(.timeElapsed)

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: templateTestInitialDraft
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("テンプレートが無い状態でテンプレートが作られると、その内容を読み込んで編集の画面にする")
    func templateCreatedLoadsTemplate() async throws {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture(hasTemplate: false)
        await fixture.appear()
        await fixture.backend.setDays(templateTestInitialDays)

        // Act

        try await fixture.listStore.configure(cohabitantId: "cohabitant")
        await fixture.settle()

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: templateTestInitialDraft
        )
        #expect(fixture.viewModel.state == expected)
        #expect(fixture.viewModel.content == .editing(hasUnsavedChanges: false))

        // Cleanup

        await fixture.listStore.stopObservingItems()
    }

}

// MARK: - 保存・作成

extension HouseworkTemplateViewModelTest.SaveCase {

    @Test("保存すると、持っているバージョンで書き込み、比較元を保存した内容にしてバージョンを進める")
    func saveSucceeds() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.deleteTapped(templateTestLaundry.id, day: .thursday))

        // Act

        fixture.viewModel.send(.saveTapped)
        await fixture.settle()

        // Assert

        let savedDraft = HouseworkTemplateDraft(days: [
            .monday: [templateTestLaundry, templateTestCleaning],
            .thursday: [],
        ])
        let expected = HouseworkTemplateViewModel.State(
            initialDraft: savedDraft,
            editingDraft: savedDraft,
            editorContext: .init(currentActiveEditors: [], currentTemplateVersion: 1)
        )
        #expect(fixture.viewModel.state == expected)
        #expect(await fixture.backend.updatedVersions == [0])
    }

    @Test("保存がバージョンの競合で失敗すると、競合の確認を出す")
    func saveConflicts() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.deleteTapped(templateTestLaundry.id, day: .thursday))
        await fixture.backend.setUpdateError(HouseworkTemplateError.versionConflict)

        // Act

        fixture.viewModel.send(.saveTapped)
        await fixture.settle()

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: HouseworkTemplateDraft(days: [
                .monday: [templateTestLaundry, templateTestCleaning],
                .thursday: [],
            ]),
            isPresentedConflictAlert: true
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("保存がそれ以外の理由で失敗すると、編集中の内容を残してエラーを出す")
    func saveFails() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.deleteTapped(templateTestLaundry.id, day: .thursday))
        await fixture.backend.setUpdateError(DomainError.noNetwork)

        // Act

        fixture.viewModel.send(.saveTapped)
        await fixture.settle()

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: HouseworkTemplateDraft(days: [
                .monday: [templateTestLaundry, templateTestCleaning],
                .thursday: [],
            ]),
            error: .noNetwork
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("競合の確認で破棄すると、編集中の内容を最新に戻し、バージョンを進める")
    func conflictDiscardConfirmed() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.deleteTapped(templateTestLaundry.id, day: .thursday))
        await fixture.backend.setDays([.init(dayOfWeek: .monday, items: [templateTestCleaning])])
        fixture.backend.versionContinuation.yield(2)
        await fixture.settle()

        // Act

        fixture.viewModel.send(.conflictDiscardConfirmed)

        // Assert

        let latestDraft = HouseworkTemplateDraft(days: [.monday: [templateTestCleaning]])
        let expected = HouseworkTemplateViewModel.State(
            initialDraft: latestDraft,
            editingDraft: latestDraft,
            editorContext: .init(currentActiveEditors: [], currentTemplateVersion: 2)
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("テンプレートを作ると、注入したIDで作る")
    func createTemplate() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture(hasTemplate: false, ids: ["new-template"])
        await fixture.appear()

        // Act

        fixture.viewModel.send(.createTemplateTapped)
        await fixture.settle()

        // Assert

        #expect(await fixture.backend.upsertedTemplates == [.init(templateId: "new-template", name: "default")])
    }

    @Test("テンプレートを作れなければ、エラーを出す")
    func createTemplateFails() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture(hasTemplate: false, ids: ["new-template"])
        await fixture.appear()
        await fixture.backend.setUpsertTemplateError(DomainError.noNetwork)

        // Act

        fixture.viewModel.send(.createTemplateTapped)
        await fixture.settle()

        // Assert

        #expect(fixture.viewModel.state == HouseworkTemplateViewModel.State(error: .noNetwork))
    }

}

// MARK: - 閉じる・ペイウォール・エラー

extension HouseworkTemplateViewModelTest.PresentationCase {

    @Test("未保存の変更が無ければ、閉じるボタンで画面を閉じる")
    func closeWithoutChanges() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()

        // Act

        fixture.viewModel.send(.closeTapped)

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: templateTestInitialDraft,
            isDismissed: true
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("未保存の変更があれば、閉じるボタンで閉じるかの確認を出す")
    func closeWithChangesAsksConfirmation() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.deleteTapped(templateTestLaundry.id, day: .thursday))

        // Act

        fixture.viewModel.send(.closeTapped)

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: HouseworkTemplateDraft(days: [
                .monday: [templateTestLaundry, templateTestCleaning],
                .thursday: [],
            ]),
            isPresentedCloseConfirm: true
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("閉じるかの確認で閉じると、画面を閉じる")
    func closeConfirmed() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()
        fixture.viewModel.send(.deleteTapped(templateTestLaundry.id, day: .thursday))
        fixture.viewModel.send(.closeTapped)

        // Act

        fixture.viewModel.send(.closeConfirmed)

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: HouseworkTemplateDraft(days: [
                .monday: [templateTestLaundry, templateTestCleaning],
                .thursday: [],
            ]),
            isDismissed: true
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("広告の「広告を消す」を押すと、イベントを送ってペイウォールを出す")
    func removeAdsTapped() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture()
        await fixture.appear()

        // Act

        fixture.viewModel.send(.removeAdsTapped)

        // Assert

        let expected = HouseworkTemplateViewModel.State(
            initialDraft: templateTestInitialDraft,
            editingDraft: templateTestInitialDraft,
            isPresentedPaywall: true
        )
        #expect(fixture.viewModel.state == expected)
        #expect(fixture.loggedEvents.value == [.advertisement(step: .template)])
    }

    @Test("エラーの表示を閉じると、エラーを消す")
    func errorDismissed() async {
        // Arrange

        let fixture = HouseworkTemplateViewModelFixture(hasTemplate: false, ids: ["new-template"])
        await fixture.appear()
        await fixture.backend.setUpsertTemplateError(DomainError.noNetwork)
        fixture.viewModel.send(.createTemplateTapped)
        await fixture.settle()

        // Act

        fixture.viewModel.send(.errorDismissed)

        // Assert

        #expect(fixture.viewModel.state == HouseworkTemplateViewModel.State())
    }

}

// MARK: - Helper

/// 今まさに編集しているパートナー
private let partnerEditor = HouseworkTemplateEditor(
    userId: "partner",
    updatedAt: templateTestNow,
    expiredAt: templateTestNow.addingTimeInterval(5 * 60)
)
