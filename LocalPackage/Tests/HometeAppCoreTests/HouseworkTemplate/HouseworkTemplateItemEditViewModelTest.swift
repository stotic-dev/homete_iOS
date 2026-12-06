//
//  HouseworkTemplateItemEditViewModelTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
@testable import HometeModel
import Testing

enum HouseworkTemplateItemEditViewModelTest {

    @MainActor struct InputCase {}
    @MainActor struct ConfirmCase {}
    @MainActor struct MemoCase {}

}

// MARK: - 入力

extension HouseworkTemplateItemEditViewModelTest.InputCase {

    @Test("追加で開いた直後は、注入したIDで何も入力していない状態にする")
    func initialStateForCreate() {
        // Act

        let viewModel = makeViewModel(mode: .create)

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .create,
            input: emptyInput,
            isPremium: false
        )
        #expect(viewModel.state == expected)
    }

    @Test("編集で開いた直後は、編集前の内容を入力にする")
    func initialStateForEdit() {
        // Act

        let viewModel = makeViewModel(mode: .edit(before: laundryInput))

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .edit(before: laundryInput),
            input: laundryInput,
            isPremium: false
        )
        #expect(viewModel.state == expected)
    }

    @Test("名前・ポイント・繰り返し方を入力すると、入力中の内容が変わる")
    func inputChanged() {
        // Arrange

        let viewModel = makeViewModel(mode: .create)

        // Act

        viewModel.send(.titleChanged("掃除"))
        viewModel.send(.pointChanged(20))
        viewModel.send(.recurrenceChanged(.init(kind: .monthly, dayOfMonth: 25)))

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .create,
            input: .init(
                itemId: newItemId,
                title: "掃除",
                point: 20,
                recurrence: .init(kind: .monthly, dayOfMonth: 25)
            ),
            isPremium: false
        )
        #expect(viewModel.state == expected)
    }

    @Test("購読の状態が変わると、プランが変わる")
    func planChanged() {
        // Arrange

        let viewModel = makeViewModel(mode: .create)

        // Act

        viewModel.send(.planChanged(isPremium: true))

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .create,
            input: emptyInput,
            isPremium: true
        )
        #expect(viewModel.state == expected)
    }

}

// MARK: - 確定・閉じる

extension HouseworkTemplateItemEditViewModelTest.ConfirmCase {

    @Test("すべて入力して確定すると、入力した内容を呼び出し側へ返して閉じる")
    func confirmReturnsInput() {
        // Arrange

        let outcomes = TestBox<[HouseworkTemplateItemEditViewModel.Outcome]>(value: [])
        let viewModel = makeViewModel(mode: .create) { outcomes.value.append($0) }
        viewModel.send(.titleChanged("掃除"))
        viewModel.send(.pointChanged(20))
        viewModel.send(.recurrenceChanged(.init(kind: .weekly, weekdays: [.monday])))

        // Act

        viewModel.send(.confirmTapped)

        // Assert

        let expected: [HouseworkTemplateItemEditViewModel.Outcome] = [
            .confirmed(.init(
                itemId: newItemId,
                title: "掃除",
                point: 20,
                recurrence: .init(kind: .weekly, weekdays: [.monday])
            )),
        ]
        #expect(outcomes.value == expected)
        #expect(viewModel.isClosed)
    }

    @Test("入力が足りなければ、確定を押しても結果を返さない")
    func confirmIgnoredWhenIncomplete() {
        // Arrange

        let outcomes = TestBox<[HouseworkTemplateItemEditViewModel.Outcome]>(value: [])
        let viewModel = makeViewModel(mode: .create) { outcomes.value.append($0) }
        viewModel.send(.titleChanged("掃除"))

        // Act

        viewModel.send(.confirmTapped)

        // Assert

        #expect(outcomes.value == [])
    }

    @Test("編集で、編集前から変わっていなければ、確定を押しても結果を返さない")
    func confirmIgnoredWithoutChanges() {
        // Arrange

        let outcomes = TestBox<[HouseworkTemplateItemEditViewModel.Outcome]>(value: [])
        let viewModel = makeViewModel(mode: .edit(before: laundryInput)) { outcomes.value.append($0) }

        // Act

        viewModel.send(.confirmTapped)

        // Assert

        #expect(outcomes.value == [])
    }

    @Test("確定を続けて押しても、結果は1度だけ返す")
    func confirmTwiceReturnsOnce() {
        // Arrange

        let outcomes = TestBox<[HouseworkTemplateItemEditViewModel.Outcome]>(value: [])
        let viewModel = makeViewModel(mode: .edit(before: laundryInput)) { outcomes.value.append($0) }
        viewModel.send(.titleChanged("洗濯物をたたむ"))
        viewModel.send(.confirmTapped)

        // Act

        viewModel.send(.confirmTapped)

        // Assert

        var edited = laundryInput
        edited.title = "洗濯物をたたむ"
        let expected: [HouseworkTemplateItemEditViewModel.Outcome] = [.confirmed(edited)]
        #expect(outcomes.value == expected)
    }

    @Test("閉じるボタンを押すと、キャンセルを返して閉じる")
    func closeReturnsCancelled() {
        // Arrange

        let outcomes = TestBox<[HouseworkTemplateItemEditViewModel.Outcome]>(value: [])
        let viewModel = makeViewModel(mode: .edit(before: laundryInput)) { outcomes.value.append($0) }

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(outcomes.value == [.cancelled])
        #expect(viewModel.isClosed)
    }

    @Test("呼び出し側が閉じた後に届いた操作は反映しない")
    func actionIgnoredAfterClose() {
        // Arrange

        let viewModel = makeViewModel(mode: .create)
        viewModel.close()

        // Act

        viewModel.send(.titleChanged("掃除"))

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .create,
            input: emptyInput,
            isPremium: false
        )
        #expect(viewModel.state == expected)
    }

}

// MARK: - メモの編集シート

extension HouseworkTemplateItemEditViewModelTest.MemoCase {

    @Test("「メモ」を押すと、入力中のメモとプランでメモの編集シートを出す")
    func memoTappedPresentsMemoEdit() {
        // Arrange

        let viewModel = makeViewModel(mode: .edit(before: laundryInput), isPremium: true)

        // Act

        viewModel.send(.memoTapped)

        // Assert

        let expected = HouseworkMemoEditViewModel.State(
            draft: HouseworkMemoDraft(original: laundryMemo),
            isPremium: true
        )
        #expect(viewModel.memoEdit?.state == expected)
    }

    @Test("メモの編集シートで追加する項目には、注入したIDを使う")
    func memoItemIdInjected() {
        // Arrange

        let viewModel = makeViewModel(mode: .create, memoItemIds: ["memo-item"])
        viewModel.send(.memoTapped)

        // Act

        viewModel.memoEdit?.send(.itemAddTapped)

        // Assert

        let expected = HouseworkMemoEditViewModel.State(
            draft: HouseworkMemoDraft(
                original: nil,
                text: "",
                checklist: [.init(id: "memo-item", title: "", isChecked: false)]
            ),
            isPremium: false
        )
        #expect(viewModel.memoEdit?.state == expected)
    }

    @Test("メモを保存すると、入力中のメモに反映し、シートを閉じる")
    func memoSavedUpdatesInput() {
        // Arrange

        let viewModel = makeViewModel(mode: .create)
        viewModel.send(.memoTapped)
        let memoEdit = viewModel.memoEdit
        memoEdit?.send(.textChanged("柔軟剤を入れる"))

        // Act

        memoEdit?.send(.saveTapped)

        // Assert

        var expectedInput = emptyInput
        expectedInput.memo = .init(text: "柔軟剤を入れる", checklist: [])
        let expected = HouseworkTemplateItemEditViewModel.State(mode: .create, input: expectedInput, isPremium: false)
        #expect(viewModel.state == expected)
        #expect(viewModel.memoEdit == nil)
    }

    @Test("メモの編集をキャンセルすると、入力中のメモを変えずにシートを閉じる")
    func memoCancelledKeepsInput() {
        // Arrange

        let viewModel = makeViewModel(mode: .edit(before: laundryInput))
        viewModel.send(.memoTapped)

        // Act

        viewModel.memoEdit?.send(.closeTapped)

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .edit(before: laundryInput),
            input: laundryInput,
            isPremium: false
        )
        #expect(viewModel.state == expected)
        #expect(viewModel.memoEdit == nil)
    }

    @Test("変更の無いメモの編集シートは、下へスワイプすると閉じる")
    func memoDismissedWithoutChanges() {
        // Arrange

        let viewModel = makeViewModel(mode: .create)
        viewModel.send(.memoTapped)
        let memoEdit = viewModel.memoEdit

        // Act

        viewModel.send(.memoDismissed)

        // Assert

        #expect(viewModel.memoEdit == nil)
        #expect(memoEdit?.isClosed == true)
    }

    @Test("書きかけのメモの編集シートは、下へスワイプしても閉じない")
    func memoDismissIgnoredWithChanges() {
        // Arrange

        let viewModel = makeViewModel(mode: .create)
        viewModel.send(.memoTapped)
        let memoEdit = viewModel.memoEdit
        memoEdit?.send(.textChanged("柔軟剤を入れる"))

        // Act

        viewModel.send(.memoDismissed)

        // Assert

        #expect(viewModel.memoEdit === memoEdit)
        #expect(memoEdit?.isClosed == false)
    }

    @Test("呼び出し側がモーダルを閉じると、出しているメモの編集シートも閉じる")
    func closeClosesMemoEdit() {
        // Arrange

        let viewModel = makeViewModel(mode: .create)
        viewModel.send(.memoTapped)
        let memoEdit = viewModel.memoEdit

        // Act

        viewModel.close()

        // Assert

        #expect(viewModel.memoEdit == nil)
        #expect(memoEdit?.isClosed == true)
    }

}

// MARK: - Helper

private let newItemId = HouseworkTemplateItem.ItemId(id: "new-item")

/// 追加で開いたときの、何も入力していない状態
private let emptyInput = TemplateItemEditInput(
    itemId: newItemId,
    title: "",
    point: nil,
    recurrence: .init(kind: .weekly)
)

private let laundryMemo = HouseworkMemo(text: "柔軟剤は少なめ", checklist: [])

private let laundryInput = TemplateItemEditInput(
    itemId: .init(id: "laundry"),
    title: "洗濯",
    point: 10,
    recurrence: .init(kind: .weekly, weekdays: [.monday, .thursday]),
    memo: laundryMemo
)

@MainActor
private func makeViewModel(
    mode: HouseworkTemplateEditMode,
    isPremium: Bool = false,
    memoItemIds: [String] = [],
    onFinish: @escaping @MainActor (HouseworkTemplateItemEditViewModel.Outcome) -> Void = { _ in }
) -> HouseworkTemplateItemEditViewModel {
    let remainingIds = TestBox(value: memoItemIds)
    return HouseworkTemplateItemEditViewModel(
        mode: mode,
        newItemId: newItemId,
        isPremium: isPremium,
        makeMemoItemId: {
            remainingIds.value.isEmpty ? "unexpected" : remainingIds.value.removeFirst()
        },
        onFinish: onFinish
    )
}
