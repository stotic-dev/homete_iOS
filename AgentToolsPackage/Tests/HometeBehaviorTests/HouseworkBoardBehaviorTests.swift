//
//  HouseworkBoardBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

@MainActor
struct HouseworkBoardBehaviorTests {

    @Test("開くと、今日の未完了の家事を並べ、未完了の家事が残る昨日に印を付ける")
    func opens() async throws {
        // Act

        let driver = try await settledBoardDriver(.houseworkBoard)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(),
            houseworkBoard: freePlanBoard()
        )
        #expect(driver.snapshot == expected)
    }

    @Test("昨日を選ぶと、昨日の未完了の家事を並べ、メニューに「今日にまわす」を出す")
    func selectYesterday() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)

        // Act

        try await driver.performAndSettle("selectDate", ["date": "2025-12-31"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(),
            houseworkBoard: freePlanBoard(selectedDate: "2025-12-31", items: [boardTrashYesterday])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("昨日の家事をメニューで今日にまわすと、昨日の印が消え、今日の未完了の家事に並ぶ")
    func postponeToToday() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)
        try await driver.performAndSettle("selectDate", ["date": "2025-12-31"])
        try await driver.performAndSettle("menu", ["id": "trash-yesterday", "action": "postponeToToday"])

        // Act

        try await driver.performAndSettle("selectDate", ["date": "2026-01-01"])

        // Assert

        // まわした先の家事のIDは、家事の一覧のStoreが毎回振り直すので、出てきた値を使う
        let snapshot = driver.snapshot
        let movedId = snapshot.houseworkBoard?.items.first?.id ?? ""
        let moved = boardItem(movedId, title: "ゴミ出し", point: 5, menuActions: todayIncompleteMenu)
        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(),
            houseworkBoard: freePlanBoard(pastIncompleteDates: [], items: [moved, boardLaundry, boardCleaning])
        )
        #expect(snapshot == expected)
    }

    @Test("今日の家事をメニューで「やらない」にすると、未完了の家事から外す")
    func remove() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)

        // Act

        try await driver.performAndSettle("menu", ["id": "laundry", "action": "remove"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(),
            houseworkBoard: freePlanBoard(items: [boardCleaning])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("ほかの家事の書き込みで一覧を組み立て直しても、未登録のテンプレートの家事をメニューで「やらない」にできる")
    func removeTemplateItemAfterListRebuilt() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoardTemplate)
        try await driver.performAndSettle("menu", ["id": "laundry", "action": "remove"])

        // Act

        try await driver.performAndSettle("menu", ["id": "template-bath-20260101", "action": "remove"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(),
            houseworkBoard: freePlanBoard(items: [boardCleaning])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("明日に同じ名前の家事があると、明日にまわす前に確認のアラートを出す")
    func postponeNeedsConfirmation() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoardPostponeSameTitle)

        // Act

        try await driver.performAndSettle("menu", ["id": "laundry", "action": "postponeToTomorrow"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: postponeConfirmationActions,
            houseworkBoard: freePlanBoard(postponeConfirmation: .init(destination: "2026-01-02", reason: "sameTitle"))
        )
        #expect(driver.snapshot == expected)
    }

    @Test("確認のアラートで了承すると、明日へまわし、今日の未完了の家事から外す")
    func postponeConfirmed() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoardPostponeSameTitle)
        try await driver.performAndSettle("menu", ["id": "laundry", "action": "postponeToTomorrow"])

        // Act

        try await driver.performAndSettle("confirmPostpone")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(),
            houseworkBoard: freePlanBoard(items: [boardCleaning])
        )
        #expect(driver.snapshot == expected)
    }

    @Test(
        "書き込みに失敗すると、エラーのアラートを出し、閉じる操作だけを並べる",
        .supported(by: .houseworkBoardWriteFailsOnce)
    )
    func writeFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoardWriteFailsOnce)

        // Act

        try await driver.performAndSettle("menu", ["id": "laundry", "action": "remove"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: [dismissErrorAction],
            houseworkBoard: freePlanBoard(error: "noNetwork")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("完了のタブに切り替えると、パートナーが完了にした家事を並べ、ハートを押せる")
    func selectCompletedTab() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoard)

        // Act

        try await driver.performAndSettle("selectTab", ["tab": "completed"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(complete: false, sendThanks: true),
            houseworkBoard: freePlanBoard(selectedTab: "completed", items: [boardCooking()])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("完了のタブでハートを押すと、ありがとうを伝え、ありがとうの演出を出す")
    func sendThanks() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)
        try await driver.performAndSettle("selectTab", ["tab": "completed"])

        // Act

        try await driver.performAndSettle("sendThanks", ["id": "cooking"])

        // Assert

        // ありがとうを伝えたので、メニューから「ありがとう」が消える
        let cooking = boardCooking(menuActions: ["addHelper", "redo", "returnToIncomplete"])
        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(complete: false),
            houseworkBoard: freePlanBoard(selectedTab: "completed", items: [cooking], thanksFeedbackCount: 1)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("完了にした家事は未完了のタブに並ばないので、「完了にする」を受け付けない")
    func completeCompletedItemRejected() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoard)

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("complete", ["id": "cooking"])
        }

        // Assert

        let expected = IntrospectionError(
            code: .invalidArguments,
            message: "id cooking の家事には「完了にする」が出ていません"
        )
        #expect(error == expected)
    }

}
