//
//  HouseworkBoardModalBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事ボードの複数選択・シート・全画面の画面と、今日の未完了の家事の一覧
@MainActor
struct HouseworkBoardModalBehaviorTests {

    @Test("選択モードで2件選んでまとめて完了にすると、選択モードを抜け、2件分をほめる")
    func bulkComplete() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)
        try driver.perform("startSelecting")
        try driver.perform("toggleSelection", ["id": "laundry"])
        try driver.perform("toggleSelection", ["id": "cleaning"])

        // Act

        try await driver.performAndSettle("bulk", ["action": "complete"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(complete: false, menu: false, openDetail: false),
            houseworkBoard: freePlanBoard(
                items: [],
                bulkCompletionCount: 1,
                lastBulkCompletion: .init(completedCount: 2, point: 30)
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("選択モードで家事を選ぶと、まとめて行える操作を並べる")
    func toggleSelection() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)
        try driver.perform("startSelecting")

        // Act

        try await driver.performAndSettle("toggleSelection", ["id": "laundry"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardHeaderActions + [
                ActionDescriptor(name: "stopSelecting", summary: "左上の閉じるボタンを押す（複数選択のモードを抜ける）"),
                ActionDescriptor(
                    name: "toggleSelection",
                    summary: "家事を選ぶ・選ぶのをやめる（選べる家事だけ）",
                    arguments: ["id"]
                ),
                ActionDescriptor(
                    name: "bulk",
                    summary: "選んだ家事にまとめて操作する（houseworkBoard.bulkActions のどれか）",
                    arguments: ["action"]
                ),
                boardAddAction,
            ],
            houseworkBoard: freePlanBoard(
                isSelecting: true,
                selectedIds: ["laundry"],
                bulkActions: ["complete", "request", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("選択モードでもタブを切り替えられ、切り替えると選択モードを抜ける")
    func selectTabWhileSelecting() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)
        try driver.perform("startSelecting")
        try driver.perform("toggleSelection", ["id": "laundry"])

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

    @Test("カレンダーで昨日を選ぶと、カレンダーを閉じて昨日の家事を並べる")
    func selectCalendarDate() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)
        try driver.perform("openCalendar")

        // Act

        try await driver.performAndSettle("selectCalendarDate", ["date": "2025-12-31"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(),
            houseworkBoard: freePlanBoard(selectedDate: "2025-12-31", items: [boardTrashYesterday])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("カレンダーの「上限を増やす」を押すと、カレンダーが閉じきってからペイウォールを出す")
    func calendarShowPremium() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)
        try driver.perform("openCalendar")

        // Act

        try await driver.performAndSettle("showPremium")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: [ActionDescriptor(name: "closePaywall", summary: "ペイウォールを閉じる")],
            houseworkBoard: freePlanBoard(fullScreen: "paywall", paywallStep: "boardDatePicker")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("追加ボタンを押すと、家事の登録のシートを出し、閉じる操作だけを並べる")
    func add() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)

        // Act

        try await driver.performAndSettle("add")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkRegister,
            availableActions: [ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる")],
            houseworkBoard: freePlanBoard(sheet: "register")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("未完了の家事の一覧で「やらない」にすると、一覧から外す")
    func incompleteListRemove() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.incompleteHouseworkList)

        // Act

        try await driver.performAndSettle("menu", ["id": "laundry", "action": "remove"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .incompleteHouseworkList,
            availableActions: [
                ActionDescriptor(
                    name: "complete",
                    summary: "家事の「完了にする」を押す（完了にするシートを出す）",
                    arguments: ["id"]
                ),
                boardMenuAction,
            ],
            incompleteHouseworkList: .init(items: [listCleaning])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("未完了の家事の一覧に無い家事は、「完了にする」を受け付けない")
    func incompleteListCompleteCompletedItemRejected() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.incompleteHouseworkList)

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("complete", ["id": "cooking"])
        }

        // Assert

        let expected = IntrospectionError(code: .invalidArguments, message: "id cooking の家事は一覧にありません")
        #expect(error == expected)
    }

}
