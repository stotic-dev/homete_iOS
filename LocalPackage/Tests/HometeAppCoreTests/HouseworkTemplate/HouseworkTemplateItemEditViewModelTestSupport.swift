//
//  HouseworkTemplateItemEditViewModelTestSupport.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
@testable import HometeModel
import Testing

let itemEditTestNewItemId = HouseworkTemplateItem.ItemId(id: "new-item")

/// 追加で開いたときの、何も入力していない状態
let itemEditTestEmptyInput = TemplateItemEditInput(
    itemId: itemEditTestNewItemId,
    title: "",
    point: nil,
    recurrence: .init(kind: .weekly)
)

let itemEditTestLaundryMemo = HouseworkMemo(text: "柔軟剤は少なめ", checklist: [])

let itemEditTestLaundryInput = TemplateItemEditInput(
    itemId: .init(id: "laundry"),
    title: "洗濯",
    point: 10,
    recurrence: .init(kind: .weekly, weekdays: [.monday, .thursday]),
    memo: itemEditTestLaundryMemo
)

@MainActor
func makeItemEditTestViewModel(
    mode: HouseworkTemplateEditMode,
    isPremium: Bool = false,
    memoItemIds: [String] = [],
    onFinish: @escaping @MainActor (HouseworkTemplateItemEditViewModel.Outcome) -> Void = { _ in }
) -> HouseworkTemplateItemEditViewModel {
    let remainingIds = TestBox(value: memoItemIds)
    return HouseworkTemplateItemEditViewModel(
        mode: mode,
        newItemId: itemEditTestNewItemId,
        isPremium: isPremium,
        makeMemoItemId: {
            remainingIds.value.isEmpty ? "unexpected" : remainingIds.value.removeFirst()
        },
        onFinish: onFinish
    )
}
