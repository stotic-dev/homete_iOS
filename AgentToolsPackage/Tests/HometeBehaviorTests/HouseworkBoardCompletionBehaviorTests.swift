//
//  HouseworkBoardCompletionBehaviorTests.swift
//  AgentToolsPackage
//

import HometeDomain
import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事ボードから完了にするシートを出し、完了の応答を待たずに閉じるとき
///
/// iOSでは、完了を押すとすぐにほめる演出を出し、見せ終えたら応答を待たずにシートを閉じる。
/// 応答の前に演出を見せ終えるため、完了を押した後は書き込みを待たずに（`perform`で）次の操作を送る
@MainActor
struct HouseworkBoardCompletionBehaviorTests {

    @Test("完了にして、応答の前に演出を見せ終えると、その場でシートを閉じ、応答の後は完了にした家事を未完了から外す")
    func finishPraiseBeforeResponse() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoard)
        try driver.perform("complete", ["id": "laundry"])
        try driver.perform("save")
        let isCompletingWhenFinished = driver.snapshot.houseworkComplete?.isCompleting

        // Act

        try driver.perform("finishPraise")
        let screenBeforeResponse = driver.snapshot.currentScreen
        await driver.introspector.settle()

        // Assert

        #expect(CompletionResult(
            isCompletingWhenFinished: isCompletingWhenFinished,
            screenBeforeResponse: screenBeforeResponse,
            snapshot: driver.snapshot
        ) == .init(
            isCompletingWhenFinished: true,
            screenBeforeResponse: .houseworkBoard,
            snapshot: AppSnapshot(
                currentScreen: .houseworkBoard,
                availableActions: boardDefaultActions(),
                houseworkBoard: freePlanBoard(items: [boardCleaning])
            )
        ))
    }

    @Test(
        "シートを閉じた後に書き込みが失敗すると、洗濯を未完了に戻し、ボードにエラーを出す",
        .supported(by: .houseworkBoardWriteFailsOnce)
    )
    func writeFailsAfterClose() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoardWriteFailsOnce)
        try driver.perform("complete", ["id": "laundry"])
        try driver.perform("save")

        // Act

        try driver.perform("finishPraise")
        await driver.introspector.settle()

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: [dismissErrorAction],
            houseworkBoard: freePlanBoard(error: "noNetwork")
        )
        #expect(driver.snapshot == expected)
    }

    @Test(
        "シートを閉じた後に、パートナーが先に完了にしていて弾かれると、ボードにエラーを出し、洗濯をパートナーの完了に合わせる",
        .supported(by: .houseworkBoardCompletedByPartner)
    )
    func completedByPartnerAfterClose() async throws {
        // Arrange

        let driver = try await settledBoardDriver(.houseworkBoardCompletedByPartner)
        try driver.perform("complete", ["id": "laundry"])
        try driver.perform("save")

        // Act

        try driver.perform("finishPraise")
        await driver.introspector.settle()

        // Assert

        let expectedSnapshot = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: [dismissErrorAction],
            // サーバーから取り直して、洗濯はパートナーの完了として未完了から外れる
            houseworkBoard: freePlanBoard(items: [boardCleaning], error: "houseworkChangedByOther")
        )
        let written = try await driver.serverItems().first { $0.id == "laundry" }
        #expect(CompletedByPartnerResult(snapshot: driver.snapshot, laundryExecutors: written?.executors ?? [])
            == .init(
                snapshot: expectedSnapshot,
                laundryExecutors: [.init(userId: "partner", percentage: 100, point: 10)]
            ))
    }

}

private struct CompletionResult: Equatable {

    /// 演出を見せ終えたときに、完了の応答を待っていたか
    let isCompletingWhenFinished: Bool?
    /// 演出を見せ終えた直後（応答の前）の画面
    let screenBeforeResponse: ScreenName
    let snapshot: AppSnapshot

}

private struct CompletedByPartnerResult: Equatable {

    let snapshot: AppSnapshot
    let laundryExecutors: [HouseworkExecutor]

}
