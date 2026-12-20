//
//  HouseworkMemoEditBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

@MainActor
struct HouseworkMemoEditBehaviorTests {

    /// memo-editの、開く元の画面のメモ
    private let shoppingMemo = HouseworkMemoSnapshot(
        text: "駅前のスーパーで",
        checklist: [
            .init(id: "milk", title: "牛乳", isChecked: true),
            .init(id: "egg", title: "卵"),
        ]
    )
    /// 無料プランの上限（200文字）を1文字だけ超えるテキスト
    private let overFreeLimitText = String(repeating: "あ", count: 201)

    @Test("新しく書いたテキストとチェックリストを保存すると、シートが閉じて、前後の空白と空の項目を除いたメモが開く元の画面に入る")
    func saveNewMemo() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.memoNew)
        try driver.perform("inputText", ["text": " 駅前のスーパーで\n"])
        try driver.perform("addItem")
        try driver.perform("editItem", ["id": "item-1", "title": "牛乳 "])
        try driver.perform("addItem")

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .memoEditHost,
            availableActions: memoEditHostActions,
            memoEditHost: .init(memo: .init(text: "駅前のスーパーで", checklist: [.init(id: "item-1", title: "牛乳")]))
        )
        #expect(driver.snapshot == expected)
    }

    @Test("保存した後に開き直すと、保存したメモを編集前として出し、変更が無いので保存できない")
    func reopenSavedMemo() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.memoNew)
        try driver.perform("inputText", ["text": "洗剤"])
        try await driver.performAndSettle("save")

        // Act

        try driver.perform("openMemo")

        // Assert

        let savedMemo = HouseworkMemoSnapshot(text: "洗剤")
        let expected = AppSnapshot(
            currentScreen: .houseworkMemoEdit,
            availableActions: memoEditActions(),
            memoEditHost: .init(memo: savedMemo),
            houseworkMemoEdit: .init(draft: savedMemo, characterCount: 2, maxCharacterCount: 200, canSave: false)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("書いてあるメモを開くと、テキストとチェックリストをチェックの状態ごと出し、変更が無いので保存できない")
    func openExistingMemo() async throws {
        // Act

        let driver = try await BehaviorDriver(.memoEdit)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkMemoEdit,
            availableActions: memoEditActions(hasItems: true),
            memoEditHost: .init(memo: shoppingMemo),
            houseworkMemoEdit: .init(draft: shoppingMemo, characterCount: 11, maxCharacterCount: 200, canSave: false)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("書いてあるメモから項目を消して保存すると、残した項目のチェックの状態はそのまま残る")
    func saveRemovedItem() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.memoEdit)
        try driver.perform("removeItem", ["id": "egg"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .memoEditHost,
            availableActions: memoEditHostActions,
            memoEditHost: .init(memo: .init(
                text: "駅前のスーパーで",
                checklist: [.init(id: "milk", title: "牛乳", isChecked: true)]
            ))
        )
        #expect(driver.snapshot == expected)
    }

    @Test("変更してから閉じるボタンを押すと、破棄の確認を出し、確認の操作だけを受け付ける")
    func closeWithChangesShowsConfirm() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.memoNew)
        try driver.perform("inputText", ["text": "洗剤"])

        // Act

        try driver.perform("close")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkMemoEdit,
            availableActions: discardConfirmActions,
            memoEditHost: .init(memo: nil),
            houseworkMemoEdit: .init(
                draft: .init(text: "洗剤"),
                characterCount: 2,
                maxCharacterCount: 200,
                canSave: true,
                isPresentedDiscardConfirm: true
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("破棄の確認で破棄すると、シートが閉じて、開く元の画面のメモは編集前のまま残る")
    func discardKeepsOriginalMemo() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.memoEdit)
        try driver.perform("inputText", ["text": "コンビニで"])
        try driver.perform("close")

        // Act

        try await driver.performAndSettle("confirmDiscard")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .memoEditHost,
            availableActions: memoEditHostActions,
            memoEditHost: .init(memo: shoppingMemo)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("変更があるときは、シートを下へスワイプして閉じられない")
    func dismissNotAvailableWithChanges() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.memoNew)
        try driver.perform("inputText", ["text": "洗剤"])

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("dismiss")
        }

        // Assert

        let expected = IntrospectionError(
            code: .actionNotAvailable,
            message: "dismiss は今の画面（houseworkMemoEdit）では実行できません"
        )
        #expect(error == expected)
    }

    @Test("変更が無いときにシートを下へスワイプして閉じると、開く元の画面に戻り、もう一度開ける")
    func dismissWithoutChanges() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.memoEdit)

        // Act

        try await driver.performAndSettle("dismiss")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .memoEditHost,
            availableActions: memoEditHostActions,
            memoEditHost: .init(memo: shoppingMemo)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("無料プランで上限を超えると、保存できず、プレミアムプランの案内を出す")
    func overLimitOnFreePlan() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.memoNew)

        // Act

        try driver.perform("inputText", ["text": overFreeLimitText])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkMemoEdit,
            availableActions: memoEditActions(hasChanges: true, showsUpgradeGuide: true),
            memoEditHost: .init(memo: nil),
            houseworkMemoEdit: .init(
                draft: .init(text: overFreeLimitText),
                characterCount: 201,
                maxCharacterCount: 200,
                canSave: false,
                showsUpgradeGuide: true
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("上限の案内からペイウォールを開くと、閉じるまでシートの操作を受け付けない")
    func paywallBlocksSheet() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.memoNew)
        try driver.perform("inputText", ["text": overFreeLimitText])

        // Act

        try driver.perform("showPremium")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkMemoEdit,
            availableActions: [ActionDescriptor(name: "closePaywall", summary: "ペイウォールを閉じる")],
            memoEditHost: .init(memo: nil),
            houseworkMemoEdit: .init(
                draft: .init(text: overFreeLimitText),
                characterCount: 201,
                maxCharacterCount: 200,
                canSave: false,
                showsUpgradeGuide: true,
                isPresentedPaywall: true
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("プレミアムプランなら、無料プランの上限を超えても保存できる")
    func overFreeLimitOnPremiumPlan() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.memoNewPremium)

        // Act

        try driver.perform("inputText", ["text": overFreeLimitText])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkMemoEdit,
            availableActions: memoEditActions(canSave: true, hasChanges: true),
            memoEditHost: .init(memo: nil),
            houseworkMemoEdit: .init(
                draft: .init(text: overFreeLimitText),
                characterCount: 201,
                maxCharacterCount: 5000,
                canSave: true,
                isPremium: true
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("無い項目のIDを指定すると、引数の誤りとして受け付けない")
    func editUnknownItem() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.memoEdit)

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("editItem", ["id": "bread", "title": "食パン"])
        }

        // Assert

        let expected = IntrospectionError(code: .invalidArguments, message: "id bread の項目はありません（egg・milk）")
        #expect(error == expected)
    }

}
