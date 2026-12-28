//
//  HouseworkBoardRequestBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事ボードで家事をお願いする（ADR-0087）
@MainActor
struct HouseworkBoardRequestBehaviorTests {

    /// パートナーにお願いした洗濯。2人暮らしでお願いし直せる人がいないので、行のメニューにお願いを出さない
    static let requestedLaundry = boardItem(
        "laundry",
        title: "洗濯",
        point: 10,
        menuActions: ["complete", "postponeToTomorrow", "remove"],
        requesteeId: "partner"
    )

    @Test("選んだ家事を「お願いする…」でまとめてお願いすると、2人暮らしなのでパートナーを選んだ状態でシートを出す")
    func openBulkRequest() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)
        try driver.perform("startSelecting")
        try driver.perform("toggleSelection", ["id": "laundry"])
        try driver.perform("toggleSelection", ["id": "cleaning"])

        // Act

        try await driver.performAndSettle("bulk", ["action": "request"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkRequest,
            availableActions: requestSheetActions,
            houseworkRequest: .init(
                houseworkIds: ["laundry", "cleaning"],
                selectableMemberIds: ["partner"],
                selectedMemberId: "partner",
                isReassigning: false,
                canRequest: true
            ),
            houseworkBoard: freePlanBoard(
                isSelecting: true,
                selectedIds: ["cleaning", "laundry"],
                bulkActions: ["complete", "request", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("まとめてお願いすると、選択モードを抜け、どちらもパートナーにお願いした家事として並ぶ")
    func bulkRequest() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)
        try driver.perform("startSelecting")
        try driver.perform("toggleSelection", ["id": "laundry"])
        try driver.perform("toggleSelection", ["id": "cleaning"])
        try await driver.performAndSettle("bulk", ["action": "request"])

        // Act

        try await driver.performAndSettle("request")

        // Assert

        // 2人暮らしで、パートナーのほかにお願いし直せる人がいないので、行のメニューにお願いを出さない
        let requestedMenu = ["complete", "postponeToTomorrow", "remove"]
        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(),
            houseworkBoard: freePlanBoard(items: [
                boardItem("laundry", title: "洗濯", point: 10, menuActions: requestedMenu, requesteeId: "partner"),
                boardItem("cleaning", title: "掃除", point: 20, menuActions: requestedMenu, requesteeId: "partner"),
            ])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("2人暮らしで、パートナーにお願いしている家事を1件だけ選んだときは、お願いし直せる人がいないので「お願いする…」を並べない")
    func bulkActionsForSingleRequestedHousework() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)
        try driver.perform("startSelecting")
        try driver.perform("toggleSelection", ["id": "laundry"])
        try await driver.performAndSettle("bulk", ["action": "request"])
        try await driver.performAndSettle("request")
        try driver.perform("startSelecting")

        // Act

        try driver.perform("toggleSelection", ["id": "laundry"])

        // Assert

        let expected = freePlanBoard(
            items: [Self.requestedLaundry, boardCleaning],
            isSelecting: true,
            selectedIds: ["laundry"],
            bulkActions: ["complete", "remove"]
        )
        #expect(driver.snapshot.houseworkBoard == expected)
    }

    @Test("お願いしている家事も、ほかの家事と一緒に選べば「お願いする…」を並べる")
    func bulkActionsForRequestedHouseworkWithOthers() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)
        try driver.perform("startSelecting")
        try driver.perform("toggleSelection", ["id": "laundry"])
        try await driver.performAndSettle("bulk", ["action": "request"])
        try await driver.performAndSettle("request")
        try driver.perform("startSelecting")
        try driver.perform("toggleSelection", ["id": "laundry"])

        // Act

        try driver.perform("toggleSelection", ["id": "cleaning"])

        // Assert

        let expected = freePlanBoard(
            items: [Self.requestedLaundry, boardCleaning],
            isSelecting: true,
            selectedIds: ["cleaning", "laundry"],
            bulkActions: ["complete", "request", "remove"]
        )
        #expect(driver.snapshot.houseworkBoard == expected)
    }

    @Test("行のメニューで「お願いする…」を選ぶと、その家事だけをお願いするシートを出す")
    func menuRequest() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)

        // Act

        try await driver.performAndSettle("menu", ["id": "cleaning", "action": "request"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkRequest,
            availableActions: requestSheetActions,
            houseworkRequest: .init(
                houseworkIds: ["cleaning"],
                selectableMemberIds: ["partner"],
                selectedMemberId: "partner",
                isReassigning: false,
                canRequest: true
            ),
            houseworkBoard: freePlanBoard()
        )
        #expect(driver.snapshot == expected)
    }

    /// お願いする人を選ぶシートで実行できる操作（お願いする人を選んでいる）
    private let requestSheetActions = [
        ActionDescriptor(
            name: "selectMember",
            summary: "お願いする人を選ぶ（userIdはselectableMemberIdsのどれか）",
            arguments: ["userId"]
        ),
        ActionDescriptor(name: "request", summary: "お願いするボタンを押す"),
        ActionDescriptor(name: "close", summary: "閉じるボタンを押す"),
        ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる"),
    ]

}
