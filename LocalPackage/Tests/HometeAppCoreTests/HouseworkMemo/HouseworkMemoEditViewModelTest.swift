// swiftlint:disable file_length
//
//  HouseworkMemoEditViewModelTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
@testable import HometeModel
import Testing

enum HouseworkMemoEditViewModelTest {

    @MainActor struct InputCase {}
    @MainActor struct SaveCase {}
    @MainActor struct CloseCase {}
    @MainActor struct LimitCase {}

}

// MARK: - 入力

extension HouseworkMemoEditViewModelTest.InputCase {

    @Test("開いた直後は、編集前のメモを下書きにし、確認もペイウォールも出さない")
    func initialState() {
        // Act

        let viewModel = makeViewModel(memo: existingMemo)

        // Assert

        let expected = HouseworkMemoEditViewModel.State(
            draft: HouseworkMemoDraft(original: existingMemo),
            isPremium: false
        )
        #expect(viewModel.state == expected)
    }

    @Test("テキストを入力すると、下書きのテキストが変わる")
    func textChanged() {
        // Arrange

        let viewModel = makeViewModel(memo: nil)

        // Act

        viewModel.send(.textChanged("駅前のスーパーで"))

        // Assert

        var draft = HouseworkMemoDraft(original: nil)
        draft.text = "駅前のスーパーで"
        let expected = HouseworkMemoEditViewModel.State(draft: draft, isPremium: false)
        #expect(viewModel.state == expected)
    }

    @Test("項目を追加すると、注入したIDで空の項目を末尾に足す")
    func itemAdded() {
        // Arrange

        let viewModel = makeViewModel(memo: existingMemo, itemIds: ["new-item"])

        // Act

        viewModel.send(.itemAddTapped)

        // Assert

        let draft = HouseworkMemoDraft(
            original: existingMemo,
            text: "駅前のスーパーで",
            checklist: [
                .init(id: "milk", title: "牛乳", isChecked: true),
                .init(id: "egg", title: "卵", isChecked: false),
                .init(id: "new-item", title: "", isChecked: false),
            ]
        )
        let expected = HouseworkMemoEditViewModel.State(draft: draft, isPremium: false)
        #expect(viewModel.state == expected)
    }

    @Test("項目名を変えると、その項目の名前だけが変わる")
    func itemTitleChanged() {
        // Arrange

        let viewModel = makeViewModel(memo: existingMemo)

        // Act

        viewModel.send(.itemTitleChanged(id: "egg", title: "卵（特売日に）"))

        // Assert

        let draft = HouseworkMemoDraft(
            original: existingMemo,
            text: "駅前のスーパーで",
            checklist: [
                .init(id: "milk", title: "牛乳", isChecked: true),
                .init(id: "egg", title: "卵（特売日に）", isChecked: false),
            ]
        )
        let expected = HouseworkMemoEditViewModel.State(draft: draft, isPremium: false)
        #expect(viewModel.state == expected)
    }

    @Test("項目を削除すると、その項目が外れる")
    func itemRemoved() {
        // Arrange

        let viewModel = makeViewModel(memo: existingMemo)

        // Act

        viewModel.send(.itemRemoveTapped(id: "milk"))

        // Assert

        let draft = HouseworkMemoDraft(
            original: existingMemo,
            text: "駅前のスーパーで",
            checklist: [
                .init(id: "egg", title: "卵", isChecked: false),
            ]
        )
        let expected = HouseworkMemoEditViewModel.State(draft: draft, isPremium: false)
        #expect(viewModel.state == expected)
    }

}

// MARK: - 保存

extension HouseworkMemoEditViewModelTest.SaveCase {

    @Test("保存すると、前後の空白と名前が空の項目を除いたメモを、呼び出し側へ返す")
    func saveReturnsTrimmedMemo() {
        // Arrange

        let outcomes = TestBox<[HouseworkMemoEditViewModel.Outcome]>(value: [])
        let viewModel = makeViewModel(memo: nil, itemIds: ["item-1", "item-2"]) { outcomes.value.append($0) }
        viewModel.send(.textChanged("  駅前のスーパーで\n"))
        viewModel.send(.itemAddTapped)
        viewModel.send(.itemTitleChanged(id: "item-1", title: " 牛乳 "))
        viewModel.send(.itemAddTapped)

        // Act

        viewModel.send(.saveTapped)

        // Assert

        let expected: [HouseworkMemoEditViewModel.Outcome] = [
            .saved(.init(
                text: "駅前のスーパーで",
                checklist: [.init(id: "item-1", title: "牛乳", isChecked: false)]
            )),
        ]
        #expect(outcomes.value == expected)
    }

    @Test("編集前から変わっていなければ、保存を押しても結果を返さない")
    func saveIgnoredWithoutChanges() {
        // Arrange

        let outcomes = TestBox<[HouseworkMemoEditViewModel.Outcome]>(value: [])
        let viewModel = makeViewModel(memo: existingMemo) { outcomes.value.append($0) }

        // Act

        viewModel.send(.saveTapped)

        // Assert

        #expect(outcomes.value == [])
    }

    @Test("保存した後に届いた保存（連打）では、結果をもう一度返さない")
    func saveTwiceReturnsOnce() {
        // Arrange

        let outcomes = TestBox<[HouseworkMemoEditViewModel.Outcome]>(value: [])
        let viewModel = makeViewModel(memo: nil) { outcomes.value.append($0) }
        viewModel.send(.textChanged("洗剤"))
        viewModel.send(.saveTapped)

        // Act

        viewModel.send(.saveTapped)

        // Assert

        let expected: [HouseworkMemoEditViewModel.Outcome] = [.saved(.init(text: "洗剤", checklist: []))]
        #expect(outcomes.value == expected)
    }

}

// MARK: - 閉じる

extension HouseworkMemoEditViewModelTest.CloseCase {

    @Test("変更が無いときに閉じるを押すと、確認を出さずにキャンセルを返す")
    func closeWithoutChanges() {
        // Arrange

        let outcomes = TestBox<[HouseworkMemoEditViewModel.Outcome]>(value: [])
        let viewModel = makeViewModel(memo: existingMemo) { outcomes.value.append($0) }

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(outcomes.value == [.cancelled])
    }

    @Test("変更があるときに閉じるを押すと、破棄の確認を出し、まだ結果を返さない")
    func closeWithChangesShowsConfirm() {
        // Arrange

        let outcomes = TestBox<[HouseworkMemoEditViewModel.Outcome]>(value: [])
        let viewModel = makeViewModel(memo: nil) { outcomes.value.append($0) }
        viewModel.send(.textChanged("洗剤"))

        // Act

        viewModel.send(.closeTapped)

        // Assert

        var draft = HouseworkMemoDraft(original: nil)
        draft.text = "洗剤"
        let expected = HouseworkMemoEditViewModel.State(
            draft: draft,
            isPremium: false,
            isPresentedDiscardConfirm: true
        )
        #expect(viewModel.state == expected)
        #expect(outcomes.value == [])
    }

    @Test("破棄の確認で破棄すると、キャンセルを返す")
    func discardConfirmed() {
        // Arrange

        let outcomes = TestBox<[HouseworkMemoEditViewModel.Outcome]>(value: [])
        let viewModel = makeViewModel(memo: nil) { outcomes.value.append($0) }
        viewModel.send(.textChanged("洗剤"))
        viewModel.send(.closeTapped)

        // Act

        viewModel.send(.discardConfirmed)

        // Assert

        #expect(outcomes.value == [.cancelled])
    }

    @Test("破棄の確認を破棄せずに閉じると、確認を消して入力を残す")
    func discardConfirmDismissed() {
        // Arrange

        let viewModel = makeViewModel(memo: nil)
        viewModel.send(.textChanged("洗剤"))
        viewModel.send(.closeTapped)

        // Act

        viewModel.send(.discardConfirmDismissed)

        // Assert

        var draft = HouseworkMemoDraft(original: nil)
        draft.text = "洗剤"
        let expected = HouseworkMemoEditViewModel.State(draft: draft, isPremium: false)
        #expect(viewModel.state == expected)
    }

    @Test(
        "変更があるときだけ、シートを下へスワイプして閉じられない",
        arguments: [(text: "", canDismiss: true), (text: "洗剤", canDismiss: false)]
    )
    func canDismiss(text: String, canDismiss: Bool) {
        // Arrange

        let viewModel = makeViewModel(memo: nil)

        // Act

        viewModel.send(.textChanged(text))

        // Assert

        #expect(viewModel.state.canDismiss == canDismiss)
    }

    @Test("呼び出し側がシートを閉じた後に届いた操作は、反映しない")
    func ignoresActionsAfterClose() {
        // Arrange

        let viewModel = makeViewModel(memo: nil)
        viewModel.close()

        // Act

        viewModel.send(.textChanged("洗剤"))

        // Assert

        let expected = HouseworkMemoEditViewModel.State(draft: HouseworkMemoDraft(original: nil), isPremium: false)
        #expect(viewModel.state == expected)
    }

    @Test("結果を返した後は、onFinishのクロージャを手放す")
    func releasesOnFinishAfterFinish() {
        // Arrange

        var owner: OnFinishOwner? = OnFinishOwner()
        weak let weakOwner = owner
        let viewModel = makeViewModel(memo: existingMemo) { [owner] _ in _ = owner }
        owner = nil

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(weakOwner == nil)
    }

    @Test("呼び出し側がシートを閉じた後は、onFinishのクロージャを手放す")
    func releasesOnFinishAfterClose() {
        // Arrange

        var owner: OnFinishOwner? = OnFinishOwner()
        weak let weakOwner = owner
        let viewModel = makeViewModel(memo: existingMemo) { [owner] _ in _ = owner }
        owner = nil

        // Act

        viewModel.close()

        // Assert

        #expect(weakOwner == nil)
    }

}

// MARK: - 上限

extension HouseworkMemoEditViewModelTest.LimitCase {

    @Test("無料プランで上限を超えると、保存できず、プレミアムプランの案内を出す")
    func overLimitOnFreePlan() {
        // Arrange

        let viewModel = makeViewModel(memo: nil)

        // Act

        viewModel.send(.textChanged(overFreeLimitText))

        // Assert

        let actual = LimitState(viewModel.state)
        let expected = LimitState(canSave: false, isOverLimit: true, showsUpgradeGuide: true)
        #expect(actual == expected)
    }

    @Test("プレミアムプランなら、無料プランの上限を超えても保存できる")
    func overFreeLimitOnPremiumPlan() {
        // Arrange

        let viewModel = makeViewModel(memo: nil, isPremium: true)

        // Act

        viewModel.send(.textChanged(overFreeLimitText))

        // Assert

        let actual = LimitState(viewModel.state)
        let expected = LimitState(canSave: true, isOverLimit: false, showsUpgradeGuide: false)
        #expect(actual == expected)
    }

    @Test("シートの上でプレミアムプランを購読すると、その場で保存できるようになる")
    func planChangedLiftsLimit() {
        // Arrange

        let viewModel = makeViewModel(memo: nil)
        viewModel.send(.textChanged(overFreeLimitText))

        // Act

        viewModel.send(.planChanged(isPremium: true))

        // Assert

        let actual = LimitState(viewModel.state)
        let expected = LimitState(canSave: true, isOverLimit: false, showsUpgradeGuide: false)
        #expect(actual == expected)
    }

    @Test("上限を超えているときに保存を押しても、結果を返さない")
    func saveIgnoredOverLimit() {
        // Arrange

        let outcomes = TestBox<[HouseworkMemoEditViewModel.Outcome]>(value: [])
        let viewModel = makeViewModel(memo: nil) { outcomes.value.append($0) }
        viewModel.send(.textChanged(overFreeLimitText))

        // Act

        viewModel.send(.saveTapped)

        // Assert

        #expect(outcomes.value == [])
    }

    @Test("シートの上でプレミアムプランが切れると、その場で保存できなくなり、案内を出す")
    func planChangedToFreeShowsGuide() {
        // Arrange

        let viewModel = makeViewModel(memo: nil, isPremium: true)
        viewModel.send(.textChanged(overFreeLimitText))

        // Act

        viewModel.send(.planChanged(isPremium: false))

        // Assert

        let actual = LimitState(viewModel.state)
        let expected = LimitState(canSave: false, isOverLimit: true, showsUpgradeGuide: true)
        #expect(actual == expected)
    }

    @Test("「プレミアムプランを見る」を押すと、ペイウォールを出す")
    func upgradeTapped() {
        // Arrange

        let viewModel = makeViewModel(memo: nil)

        // Act

        viewModel.send(.upgradeTapped)

        // Assert

        let expected = HouseworkMemoEditViewModel.State(
            draft: HouseworkMemoDraft(original: nil),
            isPremium: false,
            isPresentedPaywall: true
        )
        #expect(viewModel.state == expected)
    }

    @Test("ペイウォールを閉じると、ペイウォールを消す")
    func paywallDismissed() {
        // Arrange

        let viewModel = makeViewModel(memo: nil)
        viewModel.send(.upgradeTapped)

        // Act

        viewModel.send(.paywallDismissed)

        // Assert

        let expected = HouseworkMemoEditViewModel.State(draft: HouseworkMemoDraft(original: nil), isPremium: false)
        #expect(viewModel.state == expected)
    }

}

// MARK: - Helper

private let existingMemo = HouseworkMemo(
    text: "駅前のスーパーで",
    checklist: [
        .init(id: "milk", title: "牛乳", isChecked: true),
        .init(id: "egg", title: "卵", isChecked: false),
    ]
)

/// 無料プランの上限（200文字）を1文字だけ超えるテキスト
private let overFreeLimitText = String(repeating: "あ", count: HouseworkMemoLimitPolicy.freeMaxCharacterCount + 1)

/// onFinishのクロージャが捕まえているかを、弱参照で確かめるためのクラス
private final class OnFinishOwner {}

/// 上限にかかわる、状態から求める値
private struct LimitState: Equatable {

    var canSave: Bool
    var isOverLimit: Bool
    var showsUpgradeGuide: Bool

    init(canSave: Bool, isOverLimit: Bool, showsUpgradeGuide: Bool) {
        self.canSave = canSave
        self.isOverLimit = isOverLimit
        self.showsUpgradeGuide = showsUpgradeGuide
    }

    init(_ state: HouseworkMemoEditViewModel.State) {
        self.init(
            canSave: state.canSave,
            isOverLimit: state.isOverLimit,
            showsUpgradeGuide: state.showsUpgradeGuide
        )
    }

}

/// - Parameter itemIds: 追加する項目に順に振るID
@MainActor
private func makeViewModel(
    memo: HouseworkMemo?,
    isPremium: Bool = false,
    itemIds: [String] = [],
    onFinish: @escaping @MainActor (HouseworkMemoEditViewModel.Outcome) -> Void = { _ in }
) -> HouseworkMemoEditViewModel {
    let remainingIds = TestBox(value: itemIds)
    return HouseworkMemoEditViewModel(
        memo: memo,
        isPremium: isPremium,
        makeItemId: {
            remainingIds.value.isEmpty ? "unexpected" : remainingIds.value.removeFirst()
        },
        onFinish: onFinish
    )
}
