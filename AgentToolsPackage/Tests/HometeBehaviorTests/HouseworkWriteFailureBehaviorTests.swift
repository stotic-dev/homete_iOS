//
//  HouseworkWriteFailureBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事詳細・手伝った人を足すシート・今日の未完了の家事の一覧で、家事の書き込みに失敗したとき
///
/// 書き込みの失敗の注入はfixtureでしか作れない（`Scenario.requiresFixture`）
@MainActor
@Suite(.supported(by: .houseworkDetailFailsOnce))
struct HouseworkWriteFailureBehaviorTests {

    @Test("家事詳細で「やらない」が失敗すると、詳細に留まってエラーを出し、閉じる操作だけが並ぶ")
    func removeFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailFailsOnce)

        // Act

        try await driver.performAndSettle("remove")

        // Assert

        #expect(driver.snapshot == laundryDetail(actions: [dismissError], error: "noNetwork"))
    }

    @Test("家事詳細のエラーを閉じると、元の操作が並び直す")
    func dismissError() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailFailsOnce)
        try await driver.performAndSettle("remove")

        // Act

        try driver.perform("dismissError")

        // Assert

        #expect(driver.snapshot == laundryDetail(actions: incompleteDetailActions))
    }

    @Test("メモのチェックの保存が失敗すると、チェックを元に戻してエラーを出す")
    func toggleMemoItemFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailFailsOnce)

        // Act

        try await driver.performAndSettle("toggleMemoItem", ["id": "softener"])

        // Assert

        #expect(driver.snapshot == laundryDetail(actions: [dismissError], error: "noNetwork"))
    }

    @Test("メモの編集シートの保存が失敗すると、シートが閉じて、メモを変えずに詳細にエラーを出す")
    func saveMemoFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailFailsOnce)
        try driver.perform("editMemo")
        try driver.perform("inputText", ["text": "ネットに入れる"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        #expect(driver.snapshot == laundryDetail(actions: [dismissError], error: "noNetwork"))
    }

    @Test("手伝った人の保存が失敗すると、シートに留まってエラーを出し、閉じる操作だけが並ぶ")
    func addHelperFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailCompletedFailsOnce)
        try driver.perform("addHelper")
        try driver.perform("toggleMember", ["userId": "own"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let cooking = HouseworkDetailItemSnapshot(
            id: "cooking",
            title: "料理",
            point: 30,
            state: "completed",
            executorIds: ["partner"]
        )
        let expected = AppSnapshot(
            currentScreen: .houseworkAddHelper,
            availableActions: [dismissError],
            houseworkDetailHost: .init(housework: cooking),
            houseworkDetail: .init(
                housework: cooking,
                image: .init(addState: "hidden"),
                primaryAction: "sendThanks",
                menuActions: ["addHelper", "redo", "returnToIncomplete", "remove"]
            ),
            houseworkAddHelper: .init(
                houseworkId: "cooking",
                title: "料理",
                selectableMemberIds: ["own", "partner"],
                lockedMemberIds: ["partner"],
                executors: [.init(userId: "own", percentage: 50), .init(userId: "partner", percentage: 50)],
                totalPoint: 30,
                canSave: true,
                error: "noNetwork"
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("今日の未完了の家事の一覧で「やらない」が失敗すると、一覧に残してエラーを出す")
    func incompleteListRemoveFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.incompleteHouseworkListFailsOnce)

        // Act

        try await driver.performAndSettle("menu", ["id": "laundry", "action": "remove"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .incompleteHouseworkList,
            availableActions: [dismissError],
            incompleteHouseworkList: .init(items: [boardCleaning, boardLaundry], error: "noNetwork")
        )
        #expect(driver.snapshot == expected)
    }

    // MARK: - Helper

    private let dismissError = ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる")

    /// detailの、未完了の洗濯の詳細で実行できる操作
    private let incompleteDetailActions = [
        ActionDescriptor(name: "complete", summary: "「完了にする」を押す（完了にするシートを出す）"),
        ActionDescriptor(name: "request", summary: "「お願いする…」を押す（お願いする人を選ぶシートを出す）"),
        ActionDescriptor(name: "postpone", summary: "「別の日にまわす…」を押す（まわす日を選ぶカレンダーを出す）"),
        ActionDescriptor(name: "remove", summary: "「やらない」を押す"),
        ActionDescriptor(name: "editMemo", summary: "メモの「編集」を押す（メモの編集シートを出す）"),
        ActionDescriptor(name: "toggleMemoItem", summary: "メモのチェックリストの項目のチェックを切り替える", arguments: ["id"]),
        ActionDescriptor(name: "showPremium", summary: "画像の欄の追加ボタンを押す（ペイウォールを出す）"),
        ActionDescriptor(name: "back", summary: "戻るボタンを押す（家事詳細を閉じる）"),
    ]

    /// detail-fails-onceの、書き込む前と変わらない未完了の洗濯の詳細
    private func laundryDetail(actions: [ActionDescriptor], error: String? = nil) -> AppSnapshot {
        let laundry = HouseworkDetailItemSnapshot(
            id: "laundry",
            title: "洗濯",
            point: 10,
            state: "incomplete",
            memo: .init(
                text: "",
                checklist: [
                    .init(id: "detergent", title: "洗剤", isChecked: true),
                    .init(id: "softener", title: "柔軟剤", isChecked: false),
                ]
            )
        )
        return AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: actions,
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: .init(addState: "premiumRequired"),
                primaryAction: "complete",
                menuActions: ["request", "postpone", "remove"],
                error: error
            )
        )
    }

}
