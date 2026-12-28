//
//  PushedHouseworkDetailBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 開く元の画面からpushで開いた家事詳細を、開き直しても続けて使える（doc/adr/0086）
@MainActor
struct PushedHouseworkDetailBehaviorTests {

    @Test("家事ボードで家事詳細を開き直してチェックリストの項目を足すと、保存済みの項目と重ならないIDを振る")
    func reopenedDetailAddsMemoItemWithNewId() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoard)
        try await driver.performAndSettle("openDetail", ["id": "laundry"])
        try driver.perform("editMemo")
        try driver.perform("addItem")
        try driver.perform("editItem", ["id": "item-1", "title": "牛乳"])
        try await driver.performAndSettle("save")
        try await driver.performAndSettle("back")
        try await driver.performAndSettle("openDetail", ["id": "laundry"])
        try driver.perform("editMemo")

        // Act

        try driver.perform("addItem")

        // Assert

        let savedMemo = HouseworkMemoSnapshot(text: "", checklist: [.init(id: "item-1", title: "牛乳")])
        let laundry = HouseworkDetailItemSnapshot(
            id: "laundry",
            title: "洗濯",
            point: 10,
            state: "incomplete",
            memo: savedMemo
        )
        var expected = AppSnapshot(
            currentScreen: .houseworkMemoEdit,
            availableActions: [
                ActionDescriptor(name: "inputText", summary: "テキストを入力する（入力欄の内容を置き換える）", arguments: ["text"]),
                ActionDescriptor(name: "addItem", summary: "「項目を追加」を押す（空の項目を末尾に足す）"),
                ActionDescriptor(name: "editItem", summary: "チェックリストの項目名を入力する", arguments: ["id", "title"]),
                ActionDescriptor(name: "removeItem", summary: "チェックリストの項目を削除する", arguments: ["id"]),
                ActionDescriptor(name: "close", summary: "閉じるボタンを押す（変更があれば破棄の確認を出す）"),
                ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる"),
            ],
            houseworkMemoEdit: .init(
                draft: .init(text: "", checklist: [.init(id: "item-1", title: "牛乳"), .init(id: "item-2", title: "")]),
                characterCount: 2,
                maxCharacterCount: 200,
                canSave: false
            ),
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: HouseworkDetailImageSnapshot(addState: "premiumRequired"),
                primaryAction: "complete",
                menuActions: ["request", "postpone", "remove"]
            )
        )
        expected.screenStack = [
            ScreenLayer(screen: .houseworkBoard, presentation: .root),
            ScreenLayer(screen: .houseworkMemoEdit, presentation: .push),
        ]
        #expect(driver.snapshot == expected)
    }

}
