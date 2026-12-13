//
//  HouseworkCompleteBehaviorTests.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain
import HometeIntrospection
import HometeScenarioSupport
import Testing

@MainActor
struct HouseworkCompleteBehaviorTests {

    // 未完了の家事は、ポイントの大きい順に並ぶ（`HouseworkItem+IncompleteDisplayOrder`）
    private let laundry = HouseworkSnapshot(id: "laundry", title: "洗濯", point: 10)
    private let cleaning = HouseworkSnapshot(id: "cleaning", title: "掃除", point: 20)
    /// シナリオの現在日時（2026/1/1 12:00 JST）と、その日の0時
    private let now = Date(timeIntervalSince1970: 1_767_236_400)
    private let today = Date(timeIntervalSince1970: 1_767_193_200)

    @Test("今日の家事を、パートナーと分けて「がんばった」で完了にすると、演出の後にシートが閉じて未完了から外れる")
    func completeWithPartner() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.today)
        try driver.perform("complete", ["id": "laundry"])
        try driver.perform("selectEffort", ["effort": "hard"])
        try driver.perform("toggleMember", ["userId": "partner"])
        try await driver.performAndSettle("save")

        // Act

        try await driver.performAndSettle("finishPraise")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .todayHousework,
            availableActions: todayActions(hasIncomplete: true),
            todayHousework: .init(incomplete: [cleaning], completedCount: 2, totalCount: 3),
            houseworkComplete: nil
        )
        #expect(driver.snapshot == expected)
        let written = try await driver.serverItems().first { $0.id == "laundry" }
        // 10ptを「がんばった」の1.2倍にした12ptを、2人で6ptずつ分ける
        let expectedItem = HouseworkItem(
            id: "laundry",
            indexedDate: .init(value: today),
            title: "洗濯",
            point: 10,
            state: .completed,
            executors: [
                .init(userId: "own", percentage: 50, point: 6),
                .init(userId: "partner", percentage: 50, point: 6),
            ],
            effort: .hard,
            executedAt: driver.expectedServerTime(written?.executedAt, fixture: now),
            templateHouseworkItemId: nil,
            createdAt: today
        )
        #expect(written == expectedItem)
    }

    @Test("完了にできた直後は、ほめる演出を出し、入力と閉じるボタンを出さない")
    func praiseAfterCompletion() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.today)
        try driver.perform("complete", ["id": "laundry"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkComplete,
            availableActions: completionActions(completed: true),
            todayHousework: .init(incomplete: [cleaning], completedCount: 2, totalCount: 3),
            houseworkComplete: .init(
                houseworkId: "laundry",
                title: "洗濯",
                effort: "normal",
                selectableMemberIds: ["own", "partner"],
                executors: [.init(userId: "own", percentage: 100)],
                totalPoint: 10,
                completedPoint: 10
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("書き込みに失敗したら、入力を残したまま失敗を出し、もう一度完了にできる", .supported(by: .completeFailsOnce))
    func completeFailsOnce() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.completeFailsOnce)
        try driver.perform("complete", ["id": "laundry"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkComplete,
            availableActions: completionActions(hasError: true),
            todayHousework: .init(incomplete: [cleaning, laundry], completedCount: 1, totalCount: 3),
            houseworkComplete: .init(
                houseworkId: "laundry",
                title: "洗濯",
                effort: "normal",
                selectableMemberIds: ["own", "partner"],
                executors: [.init(userId: "own", percentage: 100)],
                totalPoint: 10,
                error: "noNetwork"
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("パートナーが先に完了にしていたら、上書きせずに「同居人が先に変更した」失敗を出し、一覧を最新の状態に合わせる")
    func completedByPartnerFirst() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.completedByPartner)
        try driver.perform("complete", ["id": "laundry"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let expectedSnapshot = AppSnapshot(
            currentScreen: .houseworkComplete,
            availableActions: completionActions(hasError: true),
            // サーバーから取り直して、洗濯はパートナーの完了として未完了から外れる
            todayHousework: .init(incomplete: [cleaning], completedCount: 2, totalCount: 3),
            houseworkComplete: .init(
                houseworkId: "laundry",
                title: "洗濯",
                effort: "normal",
                selectableMemberIds: ["own", "partner"],
                executors: [.init(userId: "own", percentage: 100)],
                totalPoint: 10,
                error: "houseworkChangedByOther"
            )
        )
        let written = try await driver.serverItems().first { $0.id == "laundry" }
        // パートナーの完了（担当者）が残っている
        let actual = CompletedByPartnerResult(snapshot: driver.snapshot, laundryExecutors: written?.executors)
        #expect(actual == CompletedByPartnerResult(
            snapshot: expectedSnapshot,
            laundryExecutors: [.init(userId: "partner", percentage: 100, point: 10)]
        ))
    }

    @Test("CLIが操作を受け付ける前に待っても、何も書いていなければサーバーから取り直さず、パートナーの完了をまだ知らない画面のまま始まる")
    func completedByPartnerKeepsStaleScreenUntilWrite() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.completedByPartner)

        // Act

        await driver.introspector.settle()

        // Assert

        let expected = AppSnapshot(
            currentScreen: .todayHousework,
            availableActions: todayActions(hasIncomplete: true),
            todayHousework: .init(incomplete: [cleaning, laundry], completedCount: 1, totalCount: 3)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("パートナーが同じテンプレートの家事を別のIDで先に登録していたら、作らずに「登録済み」の失敗を出し、一覧を最新の状態に合わせる")
    func templateRegisteredByPartnerFirst() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.templateRegisteredByPartner)
        try driver.perform("complete", ["id": "template-trash-20260101"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let expectedSnapshot = AppSnapshot(
            currentScreen: .houseworkComplete,
            availableActions: completionActions(hasError: true),
            // サーバーから取り直して、ゴミ出しはパートナーの完了として未完了から外れる
            todayHousework: .init(incomplete: [cleaning, laundry], completedCount: 2, totalCount: 4),
            houseworkComplete: .init(
                houseworkId: "template-trash-20260101",
                title: "ゴミ出し",
                effort: "normal",
                selectableMemberIds: ["own", "partner"],
                executors: [.init(userId: "own", percentage: 100)],
                totalPoint: 5,
                error: "houseworkAlreadyRegistered"
            )
        )
        // テンプレートから出していた家事は作らない
        let writtenIds = try await driver.serverItems().map(\.id).sorted()
        let actual = TemplateRegisteredByPartnerResult(snapshot: driver.snapshot, writtenIds: writtenIds)
        #expect(actual == TemplateRegisteredByPartnerResult(
            snapshot: expectedSnapshot,
            writtenIds: ["cleaning", "cooking", "laundry", "partner-trash"]
        ))
    }

    @Test("閉じるボタンで閉じると、家事は未完了のまま残る")
    func closeWithoutCompleting() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.today)
        try driver.perform("complete", ["id": "laundry"])

        // Act

        try await driver.performAndSettle("close")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .todayHousework,
            availableActions: todayActions(hasIncomplete: true),
            todayHousework: .init(incomplete: [cleaning, laundry], completedCount: 1, totalCount: 3),
            houseworkComplete: nil
        )
        #expect(driver.snapshot == expected)
    }

    @Test("シートを出している間は、背景の「今日の家事」の操作を受け付けない")
    func backgroundActionNotAvailable() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.today)
        try driver.perform("complete", ["id": "laundry"])

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("complete", ["id": "cleaning"])
        }

        // Assert

        let expected = IntrospectionError(
            code: .actionNotAvailable,
            message: "complete は今の画面（houseworkComplete）では実行できません"
        )
        #expect(error == expected)
    }

    @Test("今日の家事が無いときは、操作が並ばない")
    func emptyHasNoActions() async throws {
        // Act

        let driver = try await BehaviorDriver(.empty)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .todayHousework,
            availableActions: [],
            todayHousework: .init(incomplete: [], completedCount: 0, totalCount: 0),
            houseworkComplete: nil
        )
        #expect(driver.snapshot == expected)
    }

}

private struct CompletedByPartnerResult: Equatable {

    let snapshot: AppSnapshot
    let laundryExecutors: [HouseworkExecutor]?

}

private struct TemplateRegisteredByPartnerResult: Equatable {

    let snapshot: AppSnapshot
    let writtenIds: [String]

}
