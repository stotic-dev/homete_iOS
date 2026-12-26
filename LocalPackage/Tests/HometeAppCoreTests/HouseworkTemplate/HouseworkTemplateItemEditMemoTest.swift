//
//  HouseworkTemplateItemEditMemoTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
@testable import HometeModel
import Testing

@MainActor
struct HouseworkTemplateItemEditMemoTest {}

// MARK: - メモの編集シート

extension HouseworkTemplateItemEditMemoTest {

    @Test("「メモ」を押すと、入力中のメモとプランでメモの編集シートを出す")
    func memoTappedPresentsMemoEdit() {
        // Arrange

        let viewModel = makeItemEditTestViewModel(mode: .edit(before: itemEditTestLaundryInput), isPremium: true)

        // Act

        viewModel.send(.memoTapped)

        // Assert

        let expected = HouseworkMemoEditViewModel.State(
            draft: HouseworkMemoDraft(original: itemEditTestLaundryMemo, text: "柔軟剤は少なめ", checklist: []),
            isPremium: true
        )
        #expect(viewModel.memoEdit?.state == expected)
    }

    @Test("メモの編集シートで追加する項目には、注入したIDを使う")
    func memoItemIdInjected() {
        // Arrange

        let viewModel = makeItemEditTestViewModel(mode: .create, memoItemIds: ["memo-item"])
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

        let viewModel = makeItemEditTestViewModel(mode: .create)
        viewModel.send(.memoTapped)
        let memoEdit = viewModel.memoEdit
        memoEdit?.send(.textChanged("柔軟剤を入れる"))

        // Act

        memoEdit?.send(.saveTapped)

        // Assert

        var expectedInput = itemEditTestEmptyInput
        expectedInput.memo = .init(text: "柔軟剤を入れる", checklist: [])
        let expected = HouseworkTemplateItemEditViewModel.State(mode: .create, input: expectedInput, isPremium: false)
        #expect(viewModel.state == expected)
        #expect(viewModel.memoEdit == nil)
    }

    @Test("メモの編集をキャンセルすると、入力中のメモを変えずにシートを閉じる")
    func memoCancelledKeepsInput() {
        // Arrange

        let viewModel = makeItemEditTestViewModel(mode: .edit(before: itemEditTestLaundryInput))
        viewModel.send(.memoTapped)

        // Act

        viewModel.memoEdit?.send(.closeTapped)

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .edit(before: itemEditTestLaundryInput),
            input: itemEditTestLaundryInput,
            isPremium: false
        )
        #expect(viewModel.state == expected)
        #expect(viewModel.memoEdit == nil)
    }

    @Test("変更の無いメモの編集シートは、下へスワイプすると閉じる")
    func memoDismissedWithoutChanges() {
        // Arrange

        let viewModel = makeItemEditTestViewModel(mode: .create)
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

        let viewModel = makeItemEditTestViewModel(mode: .create)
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

        let viewModel = makeItemEditTestViewModel(mode: .create)
        viewModel.send(.memoTapped)
        let memoEdit = viewModel.memoEdit

        // Act

        viewModel.close()

        // Assert

        #expect(viewModel.memoEdit == nil)
        #expect(memoEdit?.isClosed == true)
    }

}
