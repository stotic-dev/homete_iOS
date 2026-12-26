//
//  HouseworkDetailViewModelMemoTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

/// 家事詳細のメモの編集・チェックの操作
@MainActor
struct HouseworkDetailViewModelMemoTest {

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

    @Test("メモの「編集」を押すと、今のメモでメモの編集シートを出す")
    func editMemoTappedPresentsMemoEdit() {
        // Arrange

        let memo = HouseworkMemo(text: "柔軟剤も入れる", checklist: [])
        let viewModel = makeViewModel(item: .makeForTest(id: "laundry", title: "洗濯", memo: memo))

        // Act

        viewModel.send(.editMemoTapped)

        // Assert

        let expected = HouseworkMemoEditViewModel.State(draft: HouseworkMemoDraft(original: memo), isPremium: false)
        #expect(viewModel.memoEdit?.state == expected)
    }

    @Test("メモの編集シートで保存すると、シートを閉じてメモを保存する")
    func memoSavedSavesMemo() async {
        // Arrange

        let saved = TestBox<[MemoCall]>(value: [])
        let viewModel = makeViewModel(item: laundry, houseworkClient: .init(updateMemoHandler: { houseworkId, memo, _ in
            saved.value.append(.init(houseworkId: houseworkId, memo: memo))
        }))
        viewModel.send(.editMemoTapped)
        viewModel.memoEdit?.send(.textChanged("洗剤を買う"))

        // Act

        viewModel.memoEdit?.send(.saveTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected = MemoCall(houseworkId: "laundry", memo: .init(text: "洗剤を買う", checklist: []))
        #expect(saved.value == [expected])
        #expect(viewModel.memoEdit == nil)
    }

    @Test("メモを保存する前に同居人が完了にしていたら、メモを保存できなかったことを伝える")
    func memoSaveNotEditable() async {
        // Arrange

        let viewModel = makeViewModel(item: laundry, storedItems: [completedByPartner])
        viewModel.send(.editMemoTapped)
        viewModel.memoEdit?.send(.textChanged("洗剤を買う"))

        // Act

        viewModel.memoEdit?.send(.saveTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkDetailViewModel.State(
            item: .init(originalItem: laundry, isRegistered: true),
            isPresentedMemoNotEditableAlert: true
        )
        #expect(viewModel.state == expected)
    }

    @Test(
        "メモの編集シートを下へスワイプすると、書きかけのメモが無いときだけ閉じる",
        arguments: [(hasChanges: false, expectedClosed: true), (hasChanges: true, expectedClosed: false)]
    )
    func memoEditDismissed(hasChanges: Bool, expectedClosed: Bool) {
        // Arrange

        let viewModel = makeViewModel(item: laundry)
        viewModel.send(.editMemoTapped)
        if hasChanges {
            viewModel.memoEdit?.send(.textChanged("洗剤を買う"))
        }
        let memoEdit = viewModel.memoEdit

        // Act

        viewModel.send(.memoEditDismissed)

        // Assert

        #expect((viewModel.memoEdit == nil) == expectedClosed)
        #expect(memoEdit?.isClosed == expectedClosed)
    }

    @Test("チェックを切り替えて保存できたら、切り替えたチェックのまま保存中の表示を消す")
    func memoCheckSaved() async {
        // Arrange

        let viewModel = makeViewModel(item: makeLaundryWithChecklist(isChecked: false))

        // Act

        viewModel.send(.memoChecklistItemToggled("detergent"))
        await tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkDetailViewModel.State(
            item: .init(originalItem: makeLaundryWithChecklist(isChecked: true), isRegistered: true)
        )
        #expect(viewModel.state == expected)
    }

    @Test("チェックを保存できなかったら、切り替える前のチェックに戻して失敗を出す")
    func memoCheckSaveFailed() async {
        // Arrange

        let viewModel = makeViewModel(
            item: makeLaundryWithChecklist(isChecked: false),
            houseworkClient: .init(updateMemoHandler: { _, _, _ in throw DomainError.noNetwork })
        )

        // Act

        viewModel.send(.memoChecklistItemToggled("detergent"))
        await tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkDetailViewModel.State(
            item: .init(originalItem: makeLaundryWithChecklist(isChecked: false), isRegistered: true),
            error: .noNetwork
        )
        #expect(viewModel.state == expected)
    }

    @Test("チェックの保存中に次のチェックを切り替えても、保存は1回だけにする")
    func memoCheckToggledTwiceSavesOnce() async {
        // Arrange

        let saved = TestBox<[MemoCall]>(value: [])
        let viewModel = makeViewModel(
            item: makeLaundryWithChecklist(isChecked: false),
            houseworkClient: .init(updateMemoHandler: { houseworkId, memo, _ in
                saved.value.append(.init(houseworkId: houseworkId, memo: memo))
            })
        )
        viewModel.send(.memoChecklistItemToggled("detergent"))

        // Act

        viewModel.send(.memoChecklistItemToggled("detergent"))
        await tasks.waitUntilIdle()

        // Assert

        let expected = MemoCall(
            houseworkId: "laundry",
            memo: .init(text: "", checklist: [.init(id: "detergent", title: "洗剤", isChecked: true)])
        )
        #expect(saved.value == [expected])
    }

    // MARK: - Helper

    private let fixture = HouseworkDetailViewModelFixture()

    private var tasks: TaskTracker {
        fixture.tasks
    }

    private func makeViewModel(
        item: HouseworkItem,
        storedItems: [HouseworkItem] = [],
        houseworkClient: HouseworkClient = .previewValue
    ) -> HouseworkDetailViewModel {
        fixture.makeViewModel(item: item, storedItems: storedItems, houseworkClient: houseworkClient)
    }

    private func makeLaundryWithChecklist(isChecked: Bool) -> HouseworkItem {
        .makeForTest(
            id: "laundry",
            indexedDate: .previewDate(year: 2026, month: 1, day: 1),
            title: "洗濯",
            point: 10,
            memo: .init(text: "", checklist: [.init(id: "detergent", title: "洗剤", isChecked: isChecked)])
        )
    }

}

private struct MemoCall: Equatable {

    let houseworkId: String
    let memo: HouseworkMemo

}
