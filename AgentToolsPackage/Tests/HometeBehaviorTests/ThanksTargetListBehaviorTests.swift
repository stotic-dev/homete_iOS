//
//  ThanksTargetListBehaviorTests.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain
import HometeIntrospection
import HometeScenarioSupport
import Testing

/// ありがとうを伝えられる家事の一覧（今日・過去）と、メッセージを添えるシート
@MainActor
@Suite(.supported(by: .thanksToday))
struct ThanksTargetListBehaviorTests {

    /// 送ったありがとうと、サーバーの家事
    struct SendResult: Equatable {

        let snapshot: AppSnapshot
        let serverItems: [HouseworkItem]

    }

    @Test("今日の一覧を開くと、パートナーが今日終えた家事を、まだ送っていない料理から並べる")
    func openToday() async throws {
        // Act

        let driver = try await BehaviorDriver(.thanksToday)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .thanksTargetList,
            availableActions: listActions(canSend: true),
            thanksTargetList: .init(items: [cookingRow(), laundryRow()], notSentCount: 1)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("ハートを押すと、料理にコメントなしでありがとうを記録し、初めて伝えた演出を出す")
    func sendThanks() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.thanksToday)

        // Act

        try await driver.performAndSettle("sendThanks", ["id": "cooking"])

        // Assert

        let sentAt = try await driver.expectedServerTime(
            driver.serverItems().first { $0.id == "cooking" }?.thanks["own"]?.sentAt,
            fixture: now
        )
        let actual = try await SendResult(
            snapshot: driver.snapshot,
            serverItems: driver.serverItems().sorted { $0.id < $1.id }
        )
        let expected = SendResult(
            snapshot: AppSnapshot(
                currentScreen: .thanksTargetList,
                availableActions: listActions(canSend: false),
                thanksTargetList: .init(
                    items: [cookingRow(isSent: true), laundryRow()],
                    notSentCount: 0,
                    thanksFeedbackCount: 1
                )
            ),
            serverItems: serverItems(cookingThanks: .init(comment: nil, sentAt: sentAt))
        )
        #expect(actual == expected)
    }

    @Test("料理の行を押すと、メッセージを添えるシートを空の入力で出す")
    func openThanks() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.thanksToday)

        // Act

        try driver.perform("openThanks", ["id": "cooking"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkThanks,
            availableActions: thanksActions(canSubmit: false),
            thanksTargetList: .init(items: [cookingRow(), laundryRow()], notSentCount: 1),
            houseworkThanks: .init(houseworkId: "cooking", title: "料理", message: "", mode: "send", canSubmit: false)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("シートでメッセージを添えて送ると、コメント付きで記録してシートを閉じ、閉じきった後に演出を出す")
    func sendMessage() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.thanksToday)
        try driver.perform("openThanks", ["id": "cooking"])
        try driver.perform("inputMessage", ["message": " 助かったよ\n"])

        // Act

        try await driver.performAndSettle("send")

        // Assert

        let sentAt = try await driver.expectedServerTime(
            driver.serverItems().first { $0.id == "cooking" }?.thanks["own"]?.sentAt,
            fixture: now
        )
        let actual = try await SendResult(
            snapshot: driver.snapshot,
            serverItems: driver.serverItems().sorted { $0.id < $1.id }
        )
        let expected = SendResult(
            snapshot: AppSnapshot(
                currentScreen: .thanksTargetList,
                availableActions: listActions(canSend: false),
                thanksTargetList: .init(
                    items: [cookingRow(isSent: true, sentComment: "助かったよ"), laundryRow()],
                    notSentCount: 0,
                    thanksFeedbackCount: 1
                )
            ),
            serverItems: serverItems(cookingThanks: .init(comment: "助かったよ", sentAt: sentAt))
        )
        #expect(actual == expected)
    }

    @Test("ありがとうだけ送った洗濯の行を押すと、メッセージを書き足すシートとして出す")
    func openThanksForSent() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.thanksToday)

        // Act

        try driver.perform("openThanks", ["id": "laundry"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkThanks,
            availableActions: thanksActions(canSubmit: false),
            thanksTargetList: .init(items: [cookingRow(), laundryRow()], notSentCount: 1),
            houseworkThanks: .init(
                houseworkId: "laundry",
                title: "洗濯",
                message: "",
                mode: "addMessage",
                canSubmit: false
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("シートを下へスワイプして閉じると、送らずに一覧へ戻る")
    func dismissThanks() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.thanksToday)
        try driver.perform("openThanks", ["id": "cooking"])

        // Act

        try await driver.performAndSettle("dismiss")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .thanksTargetList,
            availableActions: listActions(canSend: true),
            thanksTargetList: .init(items: [cookingRow(), laundryRow()], notSentCount: 1)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("選択モードで料理を選んでまとめて送ると、選択モードを抜けて料理にありがとうを記録する")
    func sendBulkThanks() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.thanksToday)
        try driver.perform("startSelecting")
        try driver.perform("select", ["id": "cooking"])

        // Act

        try await driver.performAndSettle("sendBulkThanks")

        // Assert

        let sentAt = try await driver.expectedServerTime(
            driver.serverItems().first { $0.id == "cooking" }?.thanks["own"]?.sentAt,
            fixture: now
        )
        let actual = try await SendResult(
            snapshot: driver.snapshot,
            serverItems: driver.serverItems().sorted { $0.id < $1.id }
        )
        let expected = SendResult(
            snapshot: AppSnapshot(
                currentScreen: .thanksTargetList,
                availableActions: listActions(canSend: false),
                thanksTargetList: .init(
                    items: [cookingRow(isSent: true), laundryRow()],
                    notSentCount: 0,
                    selectedIds: ["cooking"],
                    thanksFeedbackCount: 1
                )
            ),
            serverItems: serverItems(cookingThanks: .init(comment: nil, sentAt: sentAt))
        )
        #expect(actual == expected)
    }

    @Test("選択モードで選ぶと、まとめて送れるようになる")
    func select() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.thanksToday)
        try driver.perform("startSelecting")

        // Act

        try driver.perform("select", ["id": "cooking"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .thanksTargetList,
            availableActions: selectingActions(hasSelection: true),
            thanksTargetList: .init(
                items: [cookingRow(), laundryRow()],
                notSentCount: 1,
                isSelecting: true,
                selectedIds: ["cooking"],
                bulkTargetIds: ["cooking"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("書き込みに失敗すると、エラーを出し、閉じるとまた送れる", .supported(by: .thanksFailsOnce))
    func sendThanksFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.thanksFailsOnce)

        // Act

        try await driver.performAndSettle("sendThanks", ["id": "cooking"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .thanksTargetList,
            availableActions: [.init(name: "dismissError", summary: "エラーのアラートを閉じる")],
            thanksTargetList: .init(items: [cookingRow(), laundryRow()], notSentCount: 1, error: "noNetwork")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("過去の一覧を開くと、昨日・2日前にパートナーが終えた家事を、日付の新しい順に並べる（今日の家事は並べない）", .supported(by: .thanksPast))
    func openPast() async throws {
        // Act

        let driver = try await BehaviorDriver(.thanksPast)
        // 昨日より前の家事は開いた時点で取得するので、取得し終えるのを待つ（CLIも起動時に待つ）
        await driver.introspector.settle()

        // Assert

        let expected = AppSnapshot(
            currentScreen: .pastThanksTargetList,
            availableActions: listActions(canSend: true),
            thanksTargetList: .init(
                items: [
                    .init(id: "shopping", title: "買い物", date: "2025-12-31", executorIds: ["partner"]),
                    .init(id: "trash", title: "ゴミ出し", date: "2025-12-31", executorIds: ["partner"]),
                    .init(id: "bath", title: "風呂掃除", date: "2025-12-30", executorIds: ["partner"]),
                ],
                notSentCount: 3
            )
        )
        #expect(driver.snapshot == expected)
    }

}
