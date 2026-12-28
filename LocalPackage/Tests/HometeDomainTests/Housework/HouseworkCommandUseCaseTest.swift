//
//  HouseworkCommandUseCaseTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

/// 家事の完了・ありがとうを関数で書き込み、それに伴うAnalyticsを送る
struct HouseworkCommandUseCaseTest {

    private struct WriteError: Error {}

    private let today = Date.previewDate(year: 2026, month: 10, day: 12)

}

// MARK: - 家事の完了

extension HouseworkCommandUseCaseTest {

    @Test("完了の関数に担当者・頑張り度・コメントを渡し、成功のAnalyticsを送る")
    func complete_success() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: "laundry", indexedDate: today, title: "洗濯", point: 20)
        let calledCommands = TestBox<[[HouseworkCompletionCommand]]>(value: [])
        let loggedEvents = TestBox<[AnalyticsEvent]>(value: [])
        let sut = makeSUT(
            commandClient: .init(complete: { commands, cohabitantId in
                #expect(cohabitantId == "cohabitant")
                calledCommands.value.append(commands)
                return []
            }),
            log: { loggedEvents.value.append($0) }
        )
        let expected = CompletionResult(
            commands: [[
                .init(
                    item: inputItem,
                    isRegistered: false,
                    executors: [.init(userId: "partner", percentage: 100)],
                    effort: .hard,
                    comment: "ありがとう"
                ),
            ]],
            events: [AnalyticsEvent(
                name: "housework",
                parameters: [
                    "action": "complete",
                    "step": "board",
                    "executor_type": "others",
                    "effort": "hard",
                    "result": "success",
                ]
            )]
        )

        // Act

        try await sut.complete(
            current: inputItem,
            reporterId: "own",
            executors: [.init(userId: "partner", percentage: 100)],
            effort: .hard,
            comment: "ありがとう",
            cohabitantId: "cohabitant",
            isRegistered: false,
            step: .board
        )

        // Assert

        let actual = CompletionResult(commands: calledCommands.value, events: loggedEvents.value)
        #expect(actual == expected)
    }

    @Test(
        "お願いされていた家事を完了にすると、完了にした人がお願いされた人かどうかをAnalyticsに載せる",
        arguments: [("own", "requestee"), ("partner", "other")]
    )
    func complete_requestedItem_logsRole(requesteeId: String, expectedRole: String) async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(
            id: "laundry",
            indexedDate: today,
            title: "洗濯",
            point: 20,
            request: .init(requesteeId: requesteeId, requesterId: "child", requestedAt: today)
        )
        let loggedEvents = TestBox<[AnalyticsEvent]>(value: [])
        let sut = makeSUT(
            commandClient: .init(complete: { _, _ in [] }),
            log: { loggedEvents.value.append($0) }
        )
        let expected = [AnalyticsEvent(
            name: "housework",
            parameters: [
                "action": "complete",
                "step": "detail",
                "executor_type": "self",
                "effort": "normal",
                "role": expectedRole,
                "result": "success",
            ]
        )]

        // Act

        try await sut.complete(
            current: inputItem,
            reporterId: "own",
            executors: [.init(userId: "own", percentage: 100)],
            effort: .normal,
            comment: "",
            cohabitantId: "cohabitant",
            isRegistered: true,
            step: .detail
        )

        // Assert

        #expect(loggedEvents.value == expected)
    }

    @Test("関数の呼び出しに失敗したら、失敗のAnalyticsを送ってエラーを投げる")
    func complete_failure() async {
        // Arrange

        let loggedEvents = TestBox<[AnalyticsEvent]>(value: [])
        let sut = makeSUT(
            commandClient: .init(complete: { _, _ in throw DomainError.noNetwork }),
            log: { loggedEvents.value.append($0) }
        )
        let expected: [AnalyticsEvent] = [
            AnalyticsEvent(
                name: "housework",
                parameters: [
                    "action": "complete",
                    "step": "app_intent",
                    "executor_type": "self",
                    "effort": "normal",
                    "result": "failure",
                ]
            ),
        ]

        // Act

        await #expect(throws: DomainError.noNetwork) {
            try await sut.complete(
                current: .makeForTest(id: "laundry", indexedDate: today, title: "洗濯", point: 20),
                reporterId: "own",
                executors: nil,
                effort: .normal,
                comment: "",
                cohabitantId: "cohabitant",
                isRegistered: true,
                step: .appIntent
            )
        }

        // Assert

        #expect(loggedEvents.value == expected)
    }

}

// MARK: - ありがとう

extension HouseworkCommandUseCaseTest {

    @Test(
        "手元で未完了に見える・送り直しに見える家事でも関数を呼び、記録するかはサーバーの結果に従う",
        arguments: [
            ("未完了", HouseworkState.incomplete, [String: HouseworkThanks]()),
            (
                "コメントなしの送り直し",
                .completed,
                ["own": HouseworkThanks(comment: "助かった", sentAt: Date(timeIntervalSince1970: 0))]
            ),
        ]
    )
    func sendThanks_leavesJudgementToServer(
        _: String,
        state: HouseworkState,
        thanks: [String: HouseworkThanks]
    ) async throws {
        // Arrange

        let calls = TestBox<[[String]]>(value: [])
        let sut = makeSUT(
            commandClient: .init(sendThanks: { houseworkIds, _, _ in
                calls.value.append(houseworkIds)
                return [.skipped]
            })
        )

        // Act

        let isFirstThanks = try await sut.sendThanks(
            current: .makeForTest(
                id: "dish",
                indexedDate: today,
                title: "皿洗い",
                state: state,
                executorId: "partner",
                thanks: thanks
            ),
            senderId: "own",
            comment: nil,
            cohabitantId: "cohabitant",
            step: .board
        )

        // Assert

        #expect(ThanksJudgementResult(calls: calls.value, isFirstThanks: isFirstThanks) == ThanksJudgementResult(
            calls: [["dish"]],
            isFirstThanks: false
        ))
    }

    @Test(
        "関数の結果から、初めての記録かどうかと送るAnalyticsを決める",
        arguments: [
            (HouseworkThanksCommandResult.recorded, true, ThanksEventKind?.some(.send)),
            (.updated, false, .some(.edit)),
            (.skipped, false, nil),
        ]
    )
    func sendThanks_result(
        result: HouseworkThanksCommandResult,
        expectedIsFirst: Bool,
        expectedEventKind: ThanksEventKind?
    ) async throws {
        // Arrange

        let expectedEvents: [AnalyticsEvent] = switch expectedEventKind {
        case .send:
            [AnalyticsEvent(
                name: "housework",
                parameters: [
                    "action": "send_thanks",
                    "step": "thanks",
                    "result": "success",
                ]
            )]

        case .edit:
            [AnalyticsEvent(
                name: "housework",
                parameters: [
                    "action": "edit_thanks",
                    "step": "thanks",
                    "result": "success",
                ]
            )]

        case nil:
            []
        }

        let loggedEvents = TestBox<[AnalyticsEvent]>(value: [])
        let sut = makeSUT(
            commandClient: .init(sendThanks: { houseworkIds, comment, cohabitantId in
                #expect(houseworkIds == ["dish"])
                #expect(comment == "助かった")
                #expect(cohabitantId == "cohabitant")
                return [result]
            }),
            log: { loggedEvents.value.append($0) }
        )
        let expected = ThanksResult(isFirst: expectedIsFirst, events: expectedEvents)

        // Act

        let isFirst = try await sut.sendThanks(
            current: completedItem(),
            senderId: "own",
            comment: "助かった",
            cohabitantId: "cohabitant",
            step: .thanks
        )

        // Assert

        let actual = ThanksResult(isFirst: isFirst, events: loggedEvents.value)
        #expect(actual == expected)
    }

    @Test("送った家事へのコメントの書き足しに失敗したら、編集の失敗のAnalyticsを送ってエラーを投げる")
    func sendThanks_editFailure() async {
        // Arrange

        let loggedEvents = TestBox<[AnalyticsEvent]>(value: [])
        let sut = makeSUT(
            commandClient: .init(sendThanks: { _, _, _ in throw WriteError() }),
            log: { loggedEvents.value.append($0) }
        )
        let expected: [AnalyticsEvent] = [AnalyticsEvent(
            name: "housework",
            parameters: [
                "action": "edit_thanks",
                "step": "thanks",
                "result": "failure",
            ]
        )]

        // Act

        await #expect(throws: WriteError.self) {
            try await sut.sendThanks(
                current: completedItem(thanks: ["own": .init(comment: nil, sentAt: today)]),
                senderId: "own",
                comment: "助かった",
                cohabitantId: "cohabitant",
                step: .thanks
            )
        }

        // Assert

        #expect(loggedEvents.value == expected)
    }

}

/// 送るはずのありがとうのAnalytics（`AnalyticsEvent`はSendableでないため、テストの引数には種類だけを渡す）
enum ThanksEventKind {

    case send
    case edit

}

private struct CompletionResult: Equatable {

    let commands: [[HouseworkCompletionCommand]]
    let events: [AnalyticsEvent]

}

private struct ThanksResult: Equatable {

    let isFirst: Bool
    let events: [AnalyticsEvent]

}

private extension HouseworkCommandUseCaseTest {

    func makeSUT(
        commandClient: HouseworkCommandClient = .previewValue,
        log: @escaping @Sendable (AnalyticsEvent) -> Void = { _ in }
    ) -> HouseworkCommandUseCase {
        .init(houseworkClient: .previewValue, commandClient: commandClient, analyticsClient: .init(log: log))
    }

    func completedItem(thanks: [String: HouseworkThanks] = [:]) -> HouseworkItem {
        .makeForTest(
            id: "dish",
            indexedDate: today,
            title: "皿洗い",
            state: .completed,
            executorId: "partner",
            executedAt: today,
            thanks: thanks
        )
    }

}

private struct ThanksJudgementResult: Equatable {

    let calls: [[String]]
    let isFirstThanks: Bool

}
