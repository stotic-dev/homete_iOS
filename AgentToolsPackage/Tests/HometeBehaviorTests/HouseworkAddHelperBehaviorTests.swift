//
//  HouseworkAddHelperBehaviorTests.swift
//  AgentToolsPackage
//

import HometeDomain
import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事詳細から開く、手伝った人を足すシート
@MainActor
struct HouseworkAddHelperBehaviorTests {

    @Test("同居人が完了にした家事の詳細で「手伝った人を追加」を押すと、もともとの担当者を外せない状態でシートを出す")
    func openAddHelper() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailCompleted)

        // Act

        try driver.perform("addHelper")

        // Assert

        let cooking = cooking(executorIds: ["partner"])
        let expected = AppSnapshot(
            currentScreen: .houseworkAddHelper,
            availableActions: addHelperActions(canSave: false),
            houseworkDetailHost: .init(housework: cooking),
            houseworkDetail: .init(
                housework: cooking,
                image: hiddenImage,
                primaryAction: "sendThanks",
                menuActions: ["addHelper", "redo", "returnToIncomplete", "remove"]
            ),
            houseworkAddHelper: .init(
                houseworkId: "cooking",
                title: "料理",
                selectableMemberIds: ["own", "partner"],
                lockedMemberIds: ["partner"],
                executors: [.init(userId: "partner", percentage: 100)],
                totalPoint: 30,
                canSave: false
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("自分を足すと、担当者を均等割りにし直し、保存できるようになる")
    func toggleMember() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailCompleted)
        try driver.perform("addHelper")

        // Act

        try driver.perform("toggleMember", ["userId": "own"])

        // Assert

        let cooking = cooking(executorIds: ["partner"])
        let expected = AppSnapshot(
            currentScreen: .houseworkAddHelper,
            availableActions: addHelperActions(canSave: true),
            houseworkDetailHost: .init(housework: cooking),
            houseworkDetail: .init(
                housework: cooking,
                image: hiddenImage,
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
                canSave: true
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("自分を足して保存すると、シートが閉じて、サーバーの家事の担当者とポイントを配り直す")
    func save() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailCompleted)
        try driver.perform("addHelper")
        try driver.perform("toggleMember", ["userId": "own"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let cooking = cooking(executorIds: ["own", "partner"])
        let expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: completedDetailActions(canAddHelper: false),
            houseworkDetailHost: .init(housework: cooking),
            houseworkDetail: .init(
                housework: cooking,
                image: hiddenImage,
                primaryAction: "sendThanks",
                menuActions: ["redo", "returnToIncomplete", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
        let serverExecutors = try await driver.serverItems().first { $0.id == "cooking" }?.executors
        let expectedExecutors: [HouseworkExecutor] = [
            .init(userId: "own", percentage: 50, point: 15),
            .init(userId: "partner", percentage: 50, point: 15),
        ]
        #expect(serverExecutors == expectedExecutors)
    }

    @Test("閉じるボタンを押すと、保存せずにシートを閉じる")
    func close() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailCompleted)
        try driver.perform("addHelper")
        try driver.perform("toggleMember", ["userId": "own"])

        // Act

        try await driver.performAndSettle("close")

        // Assert

        let cooking = cooking(executorIds: ["partner"])
        let expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: completedDetailActions(canAddHelper: true),
            houseworkDetailHost: .init(housework: cooking),
            houseworkDetail: .init(
                housework: cooking,
                image: hiddenImage,
                primaryAction: "sendThanks",
                menuActions: ["addHelper", "redo", "returnToIncomplete", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    // MARK: - Helper

    /// 完了した家事の画像の欄（追加ボタンを出さない）
    private let hiddenImage = HouseworkDetailImageSnapshot(addState: "hidden")

    /// detail-completedの料理
    private func cooking(executorIds: [String]) -> HouseworkDetailItemSnapshot {
        .init(id: "cooking", title: "料理", point: 30, state: "completed", executorIds: executorIds)
    }

    /// 手伝った人を足すシートで実行できる操作
    private func addHelperActions(canSave: Bool) -> [ActionDescriptor] {
        [
            ActionDescriptor(
                name: "toggleMember",
                summary: "担当者の選択を切り替える（もともとの担当者は外せない）",
                arguments: ["userId"]
            ),
        ] + (canSave ? [ActionDescriptor(name: "save", summary: "保存ボタンを押す")] : []) + [
            ActionDescriptor(name: "close", summary: "閉じるボタンを押す"),
            ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる"),
        ]
    }

    /// 同居人が完了にした家事の詳細で実行できる操作
    private func completedDetailActions(canAddHelper: Bool) -> [ActionDescriptor] {
        [ActionDescriptor(name: "sendThanks", summary: "「ありがとうを伝える」を押す（ありがとうを伝えるシートを出す）")]
            + (canAddHelper
                ? [ActionDescriptor(name: "addHelper", summary: "「手伝った人を追加」を押す（手伝った人を足すシートを出す）")]
                : [])
            + [
                ActionDescriptor(name: "redo", summary: "「もう一度やった」を押す"),
                ActionDescriptor(name: "returnToIncomplete", summary: "「未完了に戻す」を押す"),
                ActionDescriptor(name: "remove", summary: "「やらない」を押す"),
                ActionDescriptor(name: "back", summary: "戻るボタンを押す（家事詳細を閉じる）"),
            ]
    }

}
