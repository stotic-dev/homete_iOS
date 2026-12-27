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
                    selectableMemberIds: ["own", "partner"],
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

}

private struct OfflineResult: Equatable {

    let snapshot: AppSnapshot
    let serverItems: [HouseworkItem]

}
