// swiftlint:disable file_length
//
//  HouseworkIntentServiceTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppIntents
import HometeDomain
import Testing

struct HouseworkIntentServiceTest {

    private let now = Date.previewDate(year: 2026, month: 10, day: 12, hour: 9)
    private let today = Date.previewDate(year: 2026, month: 10, day: 12)
    private let createdAt = Date.previewDate(year: 2026, month: 10, day: 11)
    private let own = Account(id: "own", userName: "たろう", cohabitantId: "cohabitant")
    private let partner = Account(id: "partner", userName: "はなこ", cohabitantId: "cohabitant")

}

// MARK: - 家事の完了

extension HouseworkIntentServiceTest {

    @Test("今日の未完了の家事に同じ名前があれば、自分だけを担当者にして「ふつう」で完了の関数を呼ぶ")
    func completeHousework() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(
            id: "laundry",
            indexedDate: today,
            title: "洗濯",
            point: 20,
            createdAt: createdAt
        )
        let calls = TestBox<[[HouseworkCompletionCommand]]>(value: [])
        let sut = makeSUT(
            items: [inputItem],
            commandClient: .init(complete: { commands, cohabitantId in
                #expect(cohabitantId == "cohabitant")
                calls.value.append(commands)
                return commands.map { .init(
                    houseworkId: $0.item.id,
                    executors: [.solo(userId: "own", point: $0.item.point)]
                ) }
            })
        )
        let expected = CompleteResult(
            outcome: .completed(point: 20),
            calls: [[
                .init(
                    item: inputItem,
                    isRegistered: true,
                    executors: nil,
                    effort: .normal
                ),
            ]]
        )

        // Act

        let outcome = try await sut.completeHousework(title: "洗濯", now: now)

        // Assert

        #expect(CompleteResult(outcome: outcome, calls: calls.value) == expected)
    }

    @Test("今日の家事に同じ名前の家事が無い場合は、関数を呼ばずnotFoundを返す")
    func completeHouseworkNotFound() async throws {
        // Arrange

        let sut = makeSUT(
            items: [.makeForTest(id: "dish", indexedDate: today, title: "皿洗い")],
            commandClient: .init(complete: { _, _ in Issue.record("呼ばない"); return [] })
        )

        // Act

        let actual = try await sut.completeHousework(title: "洗濯", now: now)

        // Assert

        #expect(actual == .notFound)
    }

    @Test("同じ名前の家事が今日はもう終わっている場合は、関数を呼ばずalreadyCompletedを返す")
    func completeHouseworkAlreadyCompleted() async throws {
        // Arrange

        let sut = makeSUT(
            items: [
                .makeForTest(
                    id: "laundry",
                    indexedDate: today,
                    title: "洗濯",
                    state: .completed,
                    executorId: "partner",
                    executedAt: now
                ),
            ],
            commandClient: .init(complete: { _, _ in Issue.record("呼ばない"); return [] })
        )

        // Act

        let actual = try await sut.completeHousework(title: "洗濯", now: now)

        // Assert

        #expect(actual == .alreadyCompleted)
    }

    @Test("テンプレートから出している未登録の家事なら、テンプレートの家事と日付から決まるIDで、家事の内容も送って完了にする")
    func completeHouseworkFromTemplate() async throws {
        // Arrange

        let templateItemId = HouseworkTemplateItem.ItemId(id: "laundry")
        let expectedItem = HouseworkItem.makeForTest(
            id: "template-laundry-20261012",
            indexedDate: today,
            title: "洗濯",
            point: 30,
            templateHouseworkItemId: templateItemId
        )
        let calls = TestBox<[[HouseworkCompletionCommand]]>(value: [])
        let sut = makeSUT(
            items: [],
            houseworkTemplateClient: .init(
                fetchTemplates: { _ in [.init(templateId: "template", name: "いつもの家事")] },
                fetchDays: { _, _ in
                    // 2026/10/12は月曜日
                    [.init(dayOfWeek: .monday, items: [
                        .init(id: templateItemId, title: "洗濯", point: 30, updatedAt: createdAt),
                    ])]
                },
                fetchMonthlyItems: { _, _ in [] }
            ),
            commandClient: .init(complete: { commands, _ in calls.value.append(commands)
                return commands.map { .init(
                    houseworkId: $0.item.id,
                    executors: [.solo(userId: "own", point: $0.item.point)]
                ) }
            })
        )
        let expected = CompleteResult(
            outcome: .completed(point: 30),
            calls: [[
                .init(
                    item: expectedItem,
                    isRegistered: false,
                    executors: nil,
                    effort: .normal
                ),
            ]]
        )

        // Act

        let outcome = try await sut.completeHousework(title: "洗濯", now: now)

        // Assert

        #expect(CompleteResult(outcome: outcome, calls: calls.value) == expected)
    }

    @Test("同じ名前の未完了の家事が複数あるときは、ダッシュボードと同じ並び（ポイントの高い順）の先頭を完了にする")
    func completeHouseworkSameTitle() async throws {
        // Arrange

        let laundry2 = HouseworkItem.makeForTest(
            id: "laundry2",
            indexedDate: today,
            title: "洗濯",
            point: 30,
            createdAt: createdAt
        )
        let calls = TestBox<[[HouseworkCompletionCommand]]>(value: [])
        let sut = makeSUT(
            items: [
                .makeForTest(id: "laundry1", indexedDate: today, title: "洗濯", point: 10, createdAt: createdAt),
                laundry2,
            ],
            commandClient: .init(complete: { commands, _ in calls.value.append(commands)
                return commands.map { .init(
                    houseworkId: $0.item.id,
                    executors: [.solo(userId: "own", point: $0.item.point)]
                ) }
            })
        )
        let expected = CompleteResult(
            outcome: .completed(point: 30),
            calls: [[
                .init(
                    item: laundry2,
                    isRegistered: true,
                    executors: nil,
                    effort: .normal
                ),
            ]]
        )

        // Act

        let outcome = try await sut.completeHousework(title: "洗濯", now: now)

        // Assert

        #expect(CompleteResult(outcome: outcome, calls: calls.value) == expected)
    }

    @Test("完了にしたら、返す前に今日のふりかえり通知を予約する")
    func completeHouseworkSchedulesReminder() async throws {
        // Arrange

        let expectedRequest = DailyCompletionReminderRequest(
            identifier: "dailyCompletionReminder-2026-10-12",
            fireDateComponents: DateComponents(year: 2026, month: 10, day: 12, hour: 21, minute: 0)
        )

        // Act

        _ = try await confirmation { confirmation in
            let sut = makeSUT(
                items: [.makeForTest(id: "laundry", indexedDate: today, title: "洗濯")],
                reminderClient: .init(schedule: { request in
                    // Assert

                    #expect(request == expectedRequest)
                    confirmation()
                })
            )
            return try await sut.completeHousework(title: "洗濯", now: now)
        }
    }

    @Test("通信できず関数を呼べなければ、ふりかえり通知を予約せずにエラーを投げる")
    func completeHouseworkNoNetwork() async {
        // Arrange

        let sut = makeSUT(
            items: [.makeForTest(id: "laundry", indexedDate: today, title: "洗濯")],
            reminderClient: .init(schedule: { _ in Issue.record("予約しない") }),
            commandClient: .init(complete: { _, _ in throw DomainError.noNetwork })
        )

        // Act

        await #expect(throws: DomainError.noNetwork) {
            try await sut.completeHousework(title: "洗濯", now: now)
        }
    }

}

// MARK: - ありがとう

extension HouseworkIntentServiceTest {

    @Test("同居人が終えた家事のうち、まだありがとうを送っていないものを、担当した人の名前と一緒に返す")
    func thanksCandidates() async throws {
        // Arrange

        let notSentItem = HouseworkItem.makeForTest(
            id: "dish",
            indexedDate: today,
            title: "皿洗い",
            state: .completed,
            executorId: "partner",
            executedAt: now
        )
        let sut = makeSUT(
            items: [
                notSentItem,
                .makeForTest(
                    id: "laundry",
                    indexedDate: today,
                    title: "洗濯",
                    state: .completed,
                    executorId: "partner",
                    executedAt: now,
                    thanks: ["own": .init(comment: nil, sentAt: now)]
                ),
                .makeForTest(
                    id: "bath",
                    indexedDate: today,
                    title: "お風呂掃除",
                    state: .completed,
                    executorId: "own",
                    executedAt: now
                ),
            ]
        )
        let expected = [ThanksCandidate(item: notSentItem, executorNames: ["はなこ"])]

        // Act

        let actual = try await sut.thanksCandidates(now: now)

        // Assert

        #expect(actual == expected)
    }

    @Test("アプリの一覧と同じく今日の家事だけを候補にし、昨日の夜遅くに終えた家事は含めない")
    func thanksCandidatesDateBoundary() async throws {
        // Arrange

        let todayItem = HouseworkItem.makeForTest(
            id: "dish",
            indexedDate: today,
            title: "皿洗い",
            state: .completed,
            executorId: "partner",
            executedAt: .previewDate(year: 2026, month: 10, day: 12, hour: 0, minute: 10)
        )
        let sut = makeSUT(
            items: [
                todayItem,
                .makeForTest(
                    id: "laundry",
                    indexedDate: .previewDate(year: 2026, month: 10, day: 11),
                    title: "洗濯",
                    state: .completed,
                    executorId: "partner",
                    executedAt: .previewDate(year: 2026, month: 10, day: 11, hour: 23, minute: 50)
                ),
            ]
        )
        let expected = [ThanksCandidate(item: todayItem, executorNames: ["はなこ"])]

        // Act

        let actual = try await sut.thanksCandidates(now: now)

        // Assert

        #expect(actual == expected)
    }

    @Test(
        "ありがとうを伝えられる家事なら、前後の空白を除いたコメントを添えて記録する。空白だけならコメントなしにする",
        arguments: [(" 助かった ", "助かった"), ("  \n ", nil)]
    )
    func sendThanks(inputComment: String, expectedComment: String?) async throws {
        // Arrange

        let calls = TestBox<[ThanksCall]>(value: [])
        let sut = makeSUT(
            items: [completedDish()],
            commandClient: .init(sendThanks: { houseworkIds, comment, cohabitantId in
                #expect(cohabitantId == "cohabitant")
                calls.value.append(.init(houseworkIds: houseworkIds, comment: comment))
                return [.recorded]
            })
        )

        let expected = ThanksResult(
            outcome: .sent(houseworkTitle: "皿洗い"),
            calls: [.init(houseworkIds: ["dish"], comment: expectedComment)]
        )

        // Act

        let outcome = try await sut.sendThanks(houseworkId: "dish", comment: inputComment, now: now)

        // Assert

        #expect(ThanksResult(outcome: outcome, calls: calls.value) == expected)
    }

    @Test("すでにありがとうを送っていた家事には、コメントの編集もせずnotFoundを返す")
    func sendThanksAlreadySent() async throws {
        // Arrange

        let sut = makeSUT(
            items: [completedDish(thanks: ["own": .init(comment: nil, sentAt: now)])],
            commandClient: .init(sendThanks: { _, _, _ in
                Issue.record("呼ばない")
                return []
            })
        )

        // Act

        let actual = try await sut.sendThanks(houseworkId: "dish", comment: "助かった", now: now)

        // Assert

        #expect(actual == .notFound)
    }

    @Test("同居人が未完了に戻していたなどで、サーバーが記録しなかったらnotFoundを返す")
    func sendThanksSkippedByServer() async throws {
        // Arrange

        let sut = makeSUT(
            items: [completedDish()],
            commandClient: .init(sendThanks: { _, _, _ in [.skipped] })
        )

        // Act

        let actual = try await sut.sendThanks(houseworkId: "dish", comment: nil, now: now)

        // Assert

        #expect(actual == .notFound)
    }

    @Test("通信できず関数を呼べなければ、エラーを投げる")
    func sendThanksNoNetwork() async {
        // Arrange

        let sut = makeSUT(
            items: [completedDish()],
            commandClient: .init(sendThanks: { _, _, _ in throw DomainError.noNetwork })
        )

        // Act

        await #expect(throws: DomainError.noNetwork) {
            try await sut.sendThanks(houseworkId: "dish", comment: nil, now: now)
        }
    }

}

private struct ThanksCall: Equatable {

    let houseworkIds: [String]
    let comment: String?

}

/// 完了の関数の呼び出しと、Intentに返す結果
private struct CompleteResult: Equatable {

    let outcome: CompleteHouseworkOutcome
    let calls: [[HouseworkCompletionCommand]]

}

/// ありがとうの関数の呼び出しと、Intentに返す結果
private struct ThanksResult: Equatable {

    let outcome: SendThanksOutcome
    let calls: [ThanksCall]

}

private extension HouseworkIntentServiceTest {

    func makeSUT(
        items: [HouseworkItem],
        houseworkTemplateClient: HouseworkTemplateClient = .init(),
        reminderClient: DailyCompletionReminderClient = .previewValue,
        commandClient: HouseworkCommandClient = .previewValue
    ) -> HouseworkIntentService {
        let accounts = [own.id: own, partner.id: partner]
        let houseworkClient = HouseworkClient(fetchItemsHandler: { _, _, _ in items })
        let reminderUseCase = DailyCompletionReminderUseCase(client: reminderClient)
        return .init(
            sessionUseCase: .init(
                accountAuthClient: .init(currentAuth: { .init(id: "own") }),
                accountInfoClient: .init(fetch: { accounts[$0] }),
                cohabitantClient: .init(addSnapshotListener: { _, _ in
                    AsyncThrowingStream { $0.yield(CohabitantData(id: "cohabitant", members: ["own", "partner"])) }
                }),
                houseworkClient: houseworkClient,
                houseworkTemplateClient: houseworkTemplateClient,
                frequentHouseworkClient: .init(),
                remoteConfigClient: .init(),
                currentAppVersion: "1.0.0"
            ),
            commandUseCase: .init(
                houseworkClient: houseworkClient,
                commandClient: commandClient,
                analyticsClient: .previewValue
            ),
            dailyCompletionReminderUseCase: reminderUseCase,
            calendar: .japanese
        )
    }

    func completedDish(thanks: [String: HouseworkThanks] = [:]) -> HouseworkItem {
        .makeForTest(
            id: "dish",
            indexedDate: today,
            title: "皿洗い",
            state: .completed,
            executorId: "partner",
            executedAt: now,
            thanks: thanks
        )
    }

}
