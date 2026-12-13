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

}

// MARK: - 入力

extension HouseworkTemplateItemEditViewModelTest.InputCase {

    @Test("追加で開いた直後は、注入したIDで何も入力していない状態にする")
    func initialStateForCreate() {
        // Act

        let viewModel = makeItemEditTestViewModel(mode: .create)

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .create,
            input: itemEditTestEmptyInput,
            isPremium: false
        )
        #expect(viewModel.state == expected)
    }

    @Test("編集で開いた直後は、編集前の内容を入力にする")
    func initialStateForEdit() {
        // Act

        let viewModel = makeItemEditTestViewModel(mode: .edit(before: itemEditTestLaundryInput))

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .edit(before: itemEditTestLaundryInput),
            input: itemEditTestLaundryInput,
            isPremium: false
        )
        #expect(viewModel.state == expected)
    }

    @Test("名前を入力すると、名前だけが変わる")
    func titleChanged() {
        // Arrange

        let viewModel = makeItemEditTestViewModel(mode: .edit(before: itemEditTestLaundryInput))

        // Act

        viewModel.send(.titleChanged("掃除"))

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .edit(before: itemEditTestLaundryInput),
            input: .init(
                itemId: .init(id: "laundry"),
                title: "掃除",
                point: 10,
                recurrence: .init(kind: .weekly, weekdays: [.monday, .thursday]),
                memo: itemEditTestLaundryMemo
            ),
            isPremium: false
        )
        #expect(viewModel.state == expected)
    }

    @Test("ポイントを選ぶと、ポイントだけが変わる")
    func pointChanged() {
        // Arrange

        let viewModel = makeItemEditTestViewModel(mode: .edit(before: itemEditTestLaundryInput))

        // Act

        viewModel.send(.pointChanged(20))

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .edit(before: itemEditTestLaundryInput),
            input: .init(
                itemId: .init(id: "laundry"),
                title: "洗濯",
                point: 20,
                recurrence: .init(kind: .weekly, weekdays: [.monday, .thursday]),
                memo: itemEditTestLaundryMemo
            ),
            isPremium: false
        )
        #expect(viewModel.state == expected)
    }

    @Test("繰り返し方を選ぶと、繰り返し方だけが変わる")
    func recurrenceChanged() {
        // Arrange

        let viewModel = makeItemEditTestViewModel(mode: .edit(before: itemEditTestLaundryInput))

        // Act

        viewModel.send(.recurrenceChanged(.init(kind: .monthly, dayOfMonth: 25)))

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .edit(before: itemEditTestLaundryInput),
            input: .init(
                itemId: .init(id: "laundry"),
                title: "洗濯",
                point: 10,
                recurrence: .init(kind: .monthly, dayOfMonth: 25),
                memo: itemEditTestLaundryMemo
            ),
            isPremium: false
        )
        #expect(viewModel.state == expected)
    }

    @Test("購読の状態が変わると、プランが変わる")
    func planChanged() {
        // Arrange

        let viewModel = makeItemEditTestViewModel(mode: .create)

        // Act

        viewModel.send(.planChanged(isPremium: true))

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .create,
            input: itemEditTestEmptyInput,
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
        let viewModel = makeItemEditTestViewModel(mode: .create) { outcomes.value.append($0) }
        viewModel.send(.titleChanged("掃除"))
        viewModel.send(.pointChanged(20))
        viewModel.send(.recurrenceChanged(.init(kind: .weekly, weekdays: [.monday])))

        // Act

        viewModel.send(.confirmTapped)

        // Assert

        let expected: [HouseworkTemplateItemEditViewModel.Outcome] = [
            .confirmed(.init(
                itemId: itemEditTestNewItemId,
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
        let viewModel = makeItemEditTestViewModel(mode: .create) { outcomes.value.append($0) }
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
        let viewModel = makeItemEditTestViewModel(mode: .edit(before: itemEditTestLaundryInput)) {
            outcomes.value.append($0)
        }

        // Act

        viewModel.send(.confirmTapped)

        // Assert

        #expect(outcomes.value == [])
    }

    @Test("確定を続けて押しても、結果は1度だけ返す")
    func confirmTwiceReturnsOnce() {
        // Arrange

        let outcomes = TestBox<[HouseworkTemplateItemEditViewModel.Outcome]>(value: [])
        let viewModel = makeItemEditTestViewModel(mode: .edit(before: itemEditTestLaundryInput)) {
            outcomes.value.append($0)
        }
        viewModel.send(.titleChanged("洗濯物をたたむ"))
        viewModel.send(.confirmTapped)

        // Act

        viewModel.send(.confirmTapped)

        // Assert

        var edited = itemEditTestLaundryInput
        edited.title = "洗濯物をたたむ"
        let expected: [HouseworkTemplateItemEditViewModel.Outcome] = [.confirmed(edited)]
        #expect(outcomes.value == expected)
    }

    @Test("閉じるボタンを押すと、キャンセルを返して閉じる")
    func closeReturnsCancelled() {
        // Arrange

        let outcomes = TestBox<[HouseworkTemplateItemEditViewModel.Outcome]>(value: [])
        let viewModel = makeItemEditTestViewModel(mode: .edit(before: itemEditTestLaundryInput)) {
            outcomes.value.append($0)
        }

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(outcomes.value == [.cancelled])
        #expect(viewModel.isClosed)
    }

    @Test("呼び出し側が閉じた後に届いた操作は反映しない")
    func actionIgnoredAfterClose() {
        // Arrange

        let viewModel = makeItemEditTestViewModel(mode: .create)
        viewModel.close()

        // Act

        viewModel.send(.titleChanged("掃除"))

        // Assert

        let expected = HouseworkTemplateItemEditViewModel.State(
            mode: .create,
            input: itemEditTestEmptyInput,
            isPremium: false
        )
        #expect(viewModel.state == expected)
    }

}
