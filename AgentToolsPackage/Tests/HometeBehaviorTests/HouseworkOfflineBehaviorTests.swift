//
//  HouseworkOfflineBehaviorTests.swift
//  AgentToolsPackage
//

import HometeDomain
import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 端末がオフラインと分かっているときの家事の操作
///
/// バックエンドを呼ばずに止め、画面も変えずに、オフラインのエラーを出す
@MainActor
struct HouseworkOfflineBehaviorTests {

    @Test("オフラインで今日の家事をメニューで「やらない」にすると、未完了の家事に残したままオフラインのエラーを出す")
    func removeOffline() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoardOffline)
        let serverItemsBefore = try await driver.serverItems()

        // Act

        try await driver.performAndSettle("menu", ["id": "laundry", "action": "remove"])

        // Assert

        let actual = try await OfflineResult(snapshot: driver.snapshot, serverItems: driver.serverItems())
        let expected = OfflineResult(
            snapshot: AppSnapshot(
                currentScreen: .houseworkBoard,
                availableActions: [dismissErrorAction],
                houseworkBoard: freePlanBoard(error: "offline")
            ),
            serverItems: serverItemsBefore
        )
        #expect(actual == expected)
    }

    @Test("オフラインで完了にするシートから保存すると、シートに留まってオフラインのエラーを出し、家事は未完了のまま")
    func completeOffline() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoardOffline)
        let serverItemsBefore = try await driver.serverItems()
        try driver.perform("complete", ["id": "laundry"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let actual = try await OfflineResult(snapshot: driver.snapshot, serverItems: driver.serverItems())
        let expected = OfflineResult(
            snapshot: AppSnapshot(
                currentScreen: .houseworkComplete,
                availableActions: completionActions(hasError: true),
                houseworkComplete: .init(
                    houseworkId: "laundry",
                    title: "洗濯",
                    effort: "normal",
                    selectableMembers: [.own, .partner],
                    executors: [.init(userId: "own", percentage: 100)],
                    totalPoint: 10,
                    error: "offline"
                ),
                houseworkBoard: freePlanBoard()
            ),
            serverItems: serverItemsBefore
        )
        #expect(actual == expected)
    }

    @Test("オフラインで家事詳細からお願いすると、シートに留まってオフラインのエラーを出し、家事はお願いしていないまま")
    func requestOffline() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoardOffline)
        let serverItemsBefore = try await driver.serverItems()
        try await driver.performAndSettle("openDetail", ["id": "laundry"])
        try driver.perform("request")

        // Act

        try await driver.performAndSettle("request")

        // Assert

        let actual = try await OfflineResult(snapshot: driver.snapshot, serverItems: driver.serverItems())
        let laundry = HouseworkDetailItemSnapshot(id: "laundry", title: "洗濯", point: 10, state: "incomplete")
        var expectedSnapshot = AppSnapshot(
            currentScreen: .houseworkRequest,
            availableActions: [dismissErrorAction],
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: HouseworkDetailImageSnapshot(addState: "premiumRequired"),
                primaryAction: "complete",
                menuActions: ["request", "postpone", "remove"]
            ),
            houseworkRequest: .init(
                houseworkIds: ["laundry"],
                selectableMemberIds: ["partner"],
                selectedMemberId: "partner",
                isReassigning: false,
                canRequest: true,
                error: "offline"
            )
        )
        expectedSnapshot.screenStack = [
            ScreenLayer(screen: .houseworkBoard, presentation: .root),
            ScreenLayer(screen: .houseworkRequest, presentation: .push),
        ]
        let expected = OfflineResult(snapshot: expectedSnapshot, serverItems: serverItemsBefore)
        #expect(actual == expected)
    }

    @Test("オフラインで家事ボードから選んだ家事をまとめてお願いすると、シートに留まってオフラインのエラーを出し、どれもお願いしていないまま")
    func bulkRequestOffline() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoardOffline)
        let serverItemsBefore = try await driver.serverItems()
        try driver.perform("startSelecting")
        try driver.perform("toggleSelection", ["id": "laundry"])
        try driver.perform("toggleSelection", ["id": "cleaning"])
        try await driver.performAndSettle("bulk", ["action": "request"])

        // Act

        try await driver.performAndSettle("request")

        // Assert

        let actual = try await OfflineResult(snapshot: driver.snapshot, serverItems: driver.serverItems())
        let expected = OfflineResult(
            snapshot: AppSnapshot(
                currentScreen: .houseworkRequest,
                availableActions: [dismissErrorAction],
                houseworkRequest: .init(
                    houseworkIds: ["laundry", "cleaning"],
                    selectableMemberIds: ["partner"],
                    selectedMemberId: "partner",
                    isReassigning: false,
                    canRequest: true,
                    error: "offline"
                ),
                houseworkBoard: freePlanBoard(
                    isSelecting: true,
                    selectedIds: ["cleaning", "laundry"],
                    bulkActions: ["complete", "request", "remove"]
                )
            ),
            serverItems: serverItemsBefore
        )
        #expect(actual == expected)
    }

}

private struct OfflineResult: Equatable {

    let snapshot: AppSnapshot
    let serverItems: [HouseworkItem]

}
