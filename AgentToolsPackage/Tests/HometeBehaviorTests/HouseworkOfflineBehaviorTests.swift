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

        let snapshot = driver.snapshot
        let actual = try await RequestOfflineResult(
            currentScreen: snapshot.currentScreen,
            availableActions: snapshot.availableActions,
            request: snapshot.houseworkRequest,
            housework: snapshot.houseworkDetail?.housework,
            serverItems: driver.serverItems()
        )
        let expected = RequestOfflineResult(
            currentScreen: .houseworkRequest,
            availableActions: [dismissErrorAction],
            request: .init(
                houseworkIds: ["laundry"],
                selectableMemberIds: ["partner"],
                selectedMemberId: "partner",
                isReassigning: false,
                canRequest: true,
                error: "offline"
            ),
            housework: .init(id: "laundry", title: "洗濯", point: 10, state: "incomplete"),
            serverItems: serverItemsBefore
        )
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

        let snapshot = driver.snapshot
        let actual = try await RequestOfflineResult(
            currentScreen: snapshot.currentScreen,
            availableActions: snapshot.availableActions,
            request: snapshot.houseworkRequest,
            housework: snapshot.houseworkDetail?.housework,
            serverItems: driver.serverItems()
        )
        let expected = RequestOfflineResult(
            currentScreen: .houseworkRequest,
            availableActions: [dismissErrorAction],
            request: .init(
                houseworkIds: ["laundry", "cleaning"],
                selectableMemberIds: ["partner"],
                selectedMemberId: "partner",
                isReassigning: false,
                canRequest: true,
                error: "offline"
            ),
            housework: nil,
            serverItems: serverItemsBefore
        )
        #expect(actual == expected)
    }

}

private struct OfflineResult: Equatable {

    let snapshot: AppSnapshot
    let serverItems: [HouseworkItem]

}

/// お願いのシートと、その下の家事詳細の家事、バックエンドの家事
private struct RequestOfflineResult: Equatable {

    let currentScreen: ScreenName
    let availableActions: [ActionDescriptor]
    let request: HouseworkRequestSnapshot?
    let housework: HouseworkDetailItemSnapshot?
    let serverItems: [HouseworkItem]

}
