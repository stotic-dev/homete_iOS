// swiftlint:disable file_length
//
//  HouseworkListStoreTest.swift
//  hometeTests
//
//  Created by 佐藤汰一 on 2025/09/29.
//

import Foundation
@testable import HometeDomain
import Testing

@MainActor
struct HouseworkListStoreTest {

    private let inputId = "houseworkObserveKey"
    private let inputCohabitantId = "cohabitantId"

    @MainActor
    struct UpdateStatusCase {

        private let inputId = "houseworkObserveKey"
        private let inputCohabitantId = "cohabitantId"

    }

    @Test("新しい家事をまとめて登録すると作成日時を揃えて1回の一括書き込みだけを行い、パートナーには通知を送らない")
    func register() async throws {
        // Arrange

        let inputNow = Date(timeIntervalSince1970: 1000)
        let inputDate = Date(timeIntervalSince1970: 0)
        let inputEntries = [
            NewHouseworkEntry(
                item: .makeForTest(id: 1, indexedDate: inputDate),
                source: .frequent
            ),
            NewHouseworkEntry(
                item: .makeForTest(id: 2, indexedDate: inputDate),
                source: .manual
            ),
        ]
        let expected = [
            HouseworkItem.makeForTest(id: 1, indexedDate: inputDate, createdAt: inputNow),
            HouseworkItem.makeForTest(id: 2, indexedDate: inputDate, createdAt: inputNow),
        ]

        try await confirmation { confirmation in
            let store = HouseworkListStore(
                houseworkClient: .init(createItemsHandler: { items, cohabitantId in
                    // Assert

                    #expect(items == expected)
                    #expect(cohabitantId == inputCohabitantId)
                    confirmation()
                }),
                now: { inputNow }
            )

            // Act

            try await store.register(
                newItems: inputEntries,
                cohabitantId: inputCohabitantId,
                step: .board,
                memoLimitPolicy: .free,
                imagePolicy: .free,
                uploaderId: "userA"
            )
        }
    }

    @Test("登録する家事が0件の場合は、書き込みを行わない")
    func registerWithNoItemsDoesNothing() async throws {
        // Arrange

        let store = HouseworkListStore(
            houseworkClient: .init(createItemsHandler: { _, _ in Issue.record() })
        )

        // Act

        try await store.register(
            newItems: [],
            cohabitantId: inputCohabitantId,
            step: .board,
            memoLimitPolicy: .free,
            imagePolicy: .free,
            uploaderId: "userA"
        )
    }

}

extension HouseworkListStoreTest.UpdateStatusCase {

    @Test("登録済みの家事を完了にすると、リスナーで受け取った最新の家事で完了の関数を呼び、家事の名前でドネーションする")
    func complete_registered_usesLatestItem() async throws {
        // Arrange

        let indexedDate = Date(timeIntervalSince1970: 0)
        let staleItem = HouseworkItem.makeForTest(id: 1, indexedDate: indexedDate, title: "古い名前", point: 10)
        let latestItem = HouseworkItem.makeForTest(id: 1, indexedDate: indexedDate, title: "洗濯", point: 10)
        let executors = [HouseworkExecutor(userId: "partner", percentage: 100, point: 12)]
        let calls = TestBox<[[HouseworkCompletionCommand]]>(value: [])
        let donated = TestBox<[String]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(complete: { commands, cohabitantId in
                #expect(cohabitantId == inputCohabitantId)
                calls.value.append(commands)
            }),
            intentDonationClient: .init(donateCompleteHousework: { donated.value.append($0) }),
            items: [.makeForTest(items: [latestItem])]
        )
        let expected = CompleteResult(
            calls: [[
                .init(item: latestItem, isRegistered: true, executors: executors, effort: .hard, comment: "ありがとう"),
            ]],
            donatedTitles: ["古い名前"]
        )

        // Act

        try await store.complete(
            target: staleItem,
            reporter: .init(id: "own", userName: "own", cohabitantId: inputCohabitantId),
            executors: executors,
            effort: .hard,
            comment: "ありがとう",
            cohabitantId: inputCohabitantId,
            isRegistered: true,
            step: .board
        )

        // Assert

        #expect(CompleteResult(calls: calls.value, donatedTitles: donated.value) == expected)
    }

    @Test("関数の呼び出しに失敗したら、ドネーションせずにエラーを投げる")
    func complete_failure_doesNotDonate() async {
        // Arrange

        let store = HouseworkListStore(
            houseworkCommandClient: .init(complete: { _, _ in throw DomainError.noNetwork }),
            intentDonationClient: .init(donateCompleteHousework: { _ in Issue.record("ドネーションしない") })
        )

        // Act

        await #expect(throws: DomainError.noNetwork) {
            try await store.complete(
                target: .makeForTest(id: 1),
                reporter: .init(id: "own", userName: "own", cohabitantId: inputCohabitantId),
                executors: [.solo(userId: "own", point: 10)],
                effort: .normal,
                comment: "",
                cohabitantId: inputCohabitantId,
                isRegistered: true,
                step: .board
            )
        }
    }

    @Test("もう一度やったにすると、元の家事のIDでもう一度やるの関数を呼び、Analyticsを送る")
    func redo() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: 1, state: .completed, executorId: "own")
        let calls = TestBox<[String]>(value: [])
        let logged = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(redo: { houseworkId, _ in calls.value.append(houseworkId) }),
            analyticsClient: .init(log: { logged.value.append($0) })
        )
        let expected = CallResult(calls: ["id1"], events: [AnalyticsEvent(
            name: "housework",
            parameters: [
                "action": "redo",
                "step": "detail",
                "result": "success",
            ]
        )])

        // Act

        try await store.redo(target: inputItem, cohabitantId: inputCohabitantId, step: .detail)

        // Assert

        #expect(CallResult(calls: calls.value, events: logged.value) == expected)
    }

    @Test("手伝った人を足すと、担当者を入れ替える関数を呼び、Analyticsを送る")
    func addHelpers() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: 1, point: 20, state: .completed, executorId: "own")
        let executors = [
            HouseworkExecutor(userId: "own", percentage: 50, point: 10),
            HouseworkExecutor(userId: "partner", percentage: 50, point: 10),
        ]
        let calls = TestBox<[AddHelpersCall]>(value: [])
        let logged = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(addHelpers: { houseworkId, executors, cohabitantId in
                calls.value.append(.init(houseworkId: houseworkId, executors: executors, cohabitantId: cohabitantId))
            }),
            analyticsClient: .init(log: { logged.value.append($0) }),
            items: [.makeForTest(items: [inputItem])]
        )
        let expected = AddHelpersResult(
            calls: [.init(houseworkId: "id1", executors: executors, cohabitantId: inputCohabitantId)],
            events: [AnalyticsEvent(
                name: "housework",
                parameters: [
                    "action": "add_helper",
                    "step": "detail",
                    "result": "success",
                ]
            )]
        )

        // Act

        try await store.addHelpers(
            target: inputItem,
            executors: executors,
            cohabitantId: inputCohabitantId,
            step: .detail
        )

        // Assert

        let actual = AddHelpersResult(calls: calls.value, events: logged.value)
        #expect(actual == expected)
    }

    @Test(
        "画面を開いている間に未完了へ戻された・合計ポイントが変わった家事には、関数を呼ばずAnalyticsも送らない",
        arguments: [
            (HouseworkState.incomplete, 20),
            (.completed, 30),
        ]
    )
    func addHelpers_changedWhileOpen_doesNothing(currentState: HouseworkState, currentPoint: Int) async throws {
        // Arrange

        let indexedDate = Date(timeIntervalSince1970: 0)
        let inputItem = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: indexedDate,
            point: 20,
            state: .completed,
            executorId: "own"
        )
        let currentItem = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: indexedDate,
            point: currentPoint,
            state: currentState,
            executorId: currentState == .completed ? "own" : nil
        )
        let store = HouseworkListStore(
            houseworkCommandClient: .init(addHelpers: { _, _, _ in Issue.record("呼ばない") }),
            analyticsClient: .init(log: { _ in Issue.record("送らない") }),
            items: [.makeForTest(items: [currentItem])]
        )

        // Act

        try await store.addHelpers(
            target: inputItem,
            executors: [
                .init(userId: "own", percentage: 50, point: 10),
                .init(userId: "partner", percentage: 50, point: 10),
            ],
            cohabitantId: inputCohabitantId,
            step: .detail
        )
    }

    @Test("手元の記録が追いつく前に同居人が家事を変えていて関数が受け付けなかったら、エラーにせずAnalyticsも送らない")
    func addHelpers_stateChanged_isSilent() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: 1, point: 20, state: .completed, executorId: "own")
        let store = HouseworkListStore(
            houseworkCommandClient: .init(addHelpers: { _, _, _ in throw DomainError.houseworkChangedByOther }),
            analyticsClient: .init(log: { _ in Issue.record("送らない") }),
            items: [.makeForTest(items: [inputItem])]
        )

        // Act

        try await store.addHelpers(
            target: inputItem,
            executors: [
                .init(userId: "own", percentage: 50, point: 10),
                .init(userId: "partner", percentage: 50, point: 10),
            ],
            cohabitantId: inputCohabitantId,
            step: .detail
        )
    }

    @Test("関数が受け付けなかった家事がリスナーで届かない日なら、その日の家事を取り直す")
    func addHelpers_stateChanged_reloadsUnobservedDay() async throws {
        // Arrange

        let now = Date.previewDate(year: 2026, month: 10, day: 12)
        let oldDate = Date.previewDate(year: 2026, month: 9, day: 1)
        let staleItem = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: oldDate,
            point: 20,
            state: .completed,
            executorId: "own"
        )
        let latestItem = HouseworkItem.makeForTest(id: 1, indexedDate: oldDate, point: 20, state: .incomplete)
        let fetched = TestBox<[Date]>(value: [])
        let manager = HouseworkManager(
            houseworkClient: .init(
                snapshotListenerHandler: { _, _, _, _ in AsyncThrowingStream { _ in } },
                fetchItemsHandler: { _, start, end in
                    // 最初の読み込みでは古い記録を返し、その日だけを取り直したときに最新の記録を返す
                    guard start == oldDate, end == oldDate else { return [staleItem] }
                    fetched.value.append(start)
                    return [latestItem]
                }
            )
        )
        await manager.setupObserver(
            currentTime: now,
            cohabitantId: inputCohabitantId,
            calendar: .japanese,
            storagePolicy: .premium
        )
        let store = HouseworkListStore(
            houseworkCommandClient: .init(addHelpers: { _, _, _ in throw DomainError.houseworkChangedByOther }),
            houseworkManager: manager,
            calendar: .japanese
        )

        // Act

        try await store.addHelpers(
            target: staleItem,
            executors: [
                .init(userId: "own", percentage: 50, point: 10),
                .init(userId: "partner", percentage: 50, point: 10),
            ],
            cohabitantId: inputCohabitantId,
            step: .detail
        )

        // Assert

        #expect(fetched.value == [oldDate])
    }

    @Test("未完了に戻すと、未完了に戻す関数を呼び、Analyticsを送る")
    func returnToIncomplete() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: 1, state: .completed, executorId: "own")
        let calls = TestBox<[String]>(value: [])
        let logged = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(returnToIncomplete: { houseworkIds, _ in calls.value += houseworkIds }),
            analyticsClient: .init(log: { logged.value.append($0) })
        )
        let expected = CallResult(
            calls: ["id1"],
            events: [AnalyticsEvent(
                name: "housework",
                parameters: [
                    "action": "return_incomplete",
                    "step": "detail",
                    "result": "success",
                ]
            )]
        )

        // Act

        try await store.returnToIncomplete(target: inputItem, cohabitantId: inputCohabitantId, step: .detail)

        // Assert

        #expect(CallResult(calls: calls.value, events: logged.value) == expected)
    }

    @Test("やらないにすると、登録済みかどうかを添えてやらないの関数を呼び、Analyticsを送る", arguments: [true, false])
    func remove(isRegistered: Bool) async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: 1)
        let calls = TestBox<[[HouseworkSkipCommand]]>(value: [])
        let logged = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(skip: { commands, _ in calls.value.append(commands) }),
            analyticsClient: .init(log: { logged.value.append($0) })
        )

        // Act

        try await store.remove(
            target: inputItem,
            cohabitantId: inputCohabitantId,
            isRegistered: isRegistered,
            step: .detail
        )

        // Assert

        let expected = SkipResult(
            calls: [[.init(item: inputItem, isRegistered: isRegistered)]],
            events: [AnalyticsEvent(
                name: "housework",
                parameters: [
                    "action": "delete",
                    "step": "detail",
                    "result": "success",
                ]
            )]
        )
        #expect(SkipResult(calls: calls.value, events: logged.value) == expected)
    }

    @Test("関数の呼び出しに失敗したら、失敗のAnalyticsを送ってエラーを投げる")
    func returnToIncomplete_failure() async {
        // Arrange

        let logged = TestBox<[AnalyticsEvent]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(returnToIncomplete: { _, _ in throw DomainError.noNetwork }),
            analyticsClient: .init(log: { logged.value.append($0) })
        )

        // Act

        await #expect(throws: DomainError.noNetwork) {
            try await store.returnToIncomplete(
                target: .makeForTest(id: 1),
                cohabitantId: inputCohabitantId,
                step: .detail
            )
        }

        // Assert

        #expect(logged.value == [AnalyticsEvent(
            name: "housework",
            parameters: [
                "action": "return_incomplete",
                "step": "detail",
                "result": "failure",
            ]
        )])
    }

    @Test("初めてありがとうを記録したら、trueを返してドネーションする")
    func sendThanks_recorded_donates() async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: 1, state: .completed, executorId: "executorId")
        let donated = TestBox<Int>(value: 0)
        let store = HouseworkListStore(
            houseworkCommandClient: .init(sendThanks: { _, _, _ in [.recorded] }),
            intentDonationClient: .init(donateSendThanks: { donated.value += 1 }),
            items: [.makeForTest(items: [inputItem])]
        )

        // Act

        let isRecorded = try await store.sendThanks(
            target: inputItem,
            sender: .init(id: "senderId", userName: "おくりぬし", cohabitantId: inputCohabitantId),
            comment: "お疲れ様でした！",
            cohabitantId: inputCohabitantId,
            step: .thanks
        )

        // Assert

        #expect(ThanksDonationResult(isRecorded: isRecorded, donatedCount: donated.value) == .init(
            isRecorded: true,
            donatedCount: 1
        ))
    }

    @Test(
        "コメントの書き足し・編集や、同居人が未完了に戻していて記録しなかったときは、falseを返してドネーションしない",
        arguments: [HouseworkThanksCommandResult.updated, .skipped]
    )
    func sendThanks_notRecorded_doesNotDonate(result: HouseworkThanksCommandResult) async throws {
        // Arrange

        let inputItem = HouseworkItem.makeForTest(id: 1, state: .completed, executorId: "executorId")
        let store = HouseworkListStore(
            houseworkCommandClient: .init(sendThanks: { _, _, _ in [result] }),
            intentDonationClient: .init(donateSendThanks: { Issue.record("ドネーションしない") }),
            items: [.makeForTest(items: [inputItem])]
        )

        // Act

        let actual = try await store.sendThanks(
            target: inputItem,
            sender: .init(id: "senderId", userName: "おくりぬし", cohabitantId: inputCohabitantId),
            comment: "お疲れ様でした！",
            cohabitantId: inputCohabitantId,
            step: .thanks
        )

        // Assert

        #expect(actual == false)
    }

    @Test("画面を開いている間に未完了へ戻された家事には、関数を呼ばずfalseを返す")
    func sendThanks_returnedToIncompleteWhileOpen() async throws {
        // Arrange

        let indexedDate = Date(timeIntervalSince1970: 0)
        let inputItem = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: indexedDate,
            state: .completed,
            executorId: "executorId"
        )
        let store = HouseworkListStore(
            houseworkCommandClient: .init(sendThanks: { _, _, _ in
                Issue.record("呼ばない")
                return []
            }),
            items: [.makeForTest(items: [.makeForTest(id: 1, indexedDate: indexedDate, state: .incomplete)])]
        )

        // Act

        let actual = try await store.sendThanks(
            target: inputItem,
            sender: .init(id: "senderId", userName: "おくりぬし", cohabitantId: inputCohabitantId),
            comment: nil,
            cohabitantId: inputCohabitantId,
            step: .thanks
        )

        // Assert

        #expect(actual == false)
    }

    @Test("リスナーで届かない日の家事の状態を変えたら、その日の家事を取り直して反映する")
    func complete_unobservedDay_reloads() async throws {
        // Arrange

        let now = Date.previewDate(year: 2026, month: 10, day: 12)
        let oldDate = Date.previewDate(year: 2026, month: 9, day: 1)
        let completed = HouseworkItem.makeForTest(id: 1, indexedDate: oldDate, state: .completed, executorId: "own")
        let fetched = TestBox<[Date]>(value: [])
        let manager = HouseworkManager(
            houseworkClient: .init(
                snapshotListenerHandler: { _, _, _, _ in AsyncThrowingStream { _ in } },
                fetchItemsHandler: { _, start, end in
                    // 最初の読み込みでは返さず、その日だけを取り直したときに完了した家事を返す
                    guard start == oldDate, end == oldDate else { return [] }
                    fetched.value.append(start)
                    return [completed]
                }
            )
        )
        await manager.setupObserver(
            currentTime: now,
            cohabitantId: inputCohabitantId,
            calendar: .japanese,
            storagePolicy: .premium
        )
        let store = HouseworkListStore(houseworkManager: manager, calendar: .japanese)

        // Act

        try await store.complete(
            target: .makeForTest(id: 1, indexedDate: oldDate),
            reporter: .init(id: "own", userName: "own", cohabitantId: inputCohabitantId),
            executors: [.solo(userId: "own", point: 10)],
            effort: .normal,
            comment: "",
            cohabitantId: inputCohabitantId,
            isRegistered: true,
            step: .board
        )

        // Assert

        for _ in 0 ..< 100 where store.items.item(completed) != completed {
            await Task.yield()
        }
        let actual = ReloadResult(fetchedDates: fetched.value, reflectedItem: store.items.item(completed))
        #expect(actual == ReloadResult(fetchedDates: [oldDate], reflectedItem: completed))
    }

    @Test("登録済みの家事をやらないにすると、リスナーで受け取った最新の家事とその状態を前提として送る")
    func remove_registered_sendsLatestState() async throws {
        // Arrange

        let date = Date.previewDate(year: 2026, month: 10, day: 12)
        let staleItem = HouseworkItem.makeForTest(id: 1, indexedDate: date, state: .incomplete)
        let latestItem = HouseworkItem.makeForTest(id: 1, indexedDate: date, state: .completed, executorId: "partner")
        let calls = TestBox<[[HouseworkSkipCommand]]>(value: [])
        let store = HouseworkListStore(
            houseworkCommandClient: .init(skip: { commands, _ in calls.value.append(commands) }),
            items: [.makeForTest(items: [latestItem])]
        )

        // Act

        try await store.remove(target: staleItem, cohabitantId: inputCohabitantId, isRegistered: true, step: .detail)

        // Assert

        let actual = SentSkipResult(
            commands: calls.value.flatMap(\.self),
            expectedStates: calls.value.flatMap { $0.map(\.expectedState) }
        )
        #expect(actual == SentSkipResult(
            commands: [.init(item: latestItem, isRegistered: true)],
            expectedStates: [.completed]
        ))
    }

    @Test("同居人が先に家事を変えていて関数が受け付けなかったら、リスナーで届かない日の家事を取り直してからエラーを投げる")
    func complete_changedByOther_reloadsAndThrows() async throws {
        // Arrange

        let now = Date.previewDate(year: 2026, month: 10, day: 12)
        let oldDate = Date.previewDate(year: 2026, month: 9, day: 1)
        let completedByPartner = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: oldDate,
            state: .completed,
            executorId: "partner"
        )
        let fetched = TestBox<[Date]>(value: [])
        let manager = HouseworkManager(
            houseworkClient: .init(
                snapshotListenerHandler: { _, _, _, _ in AsyncThrowingStream { _ in } },
                fetchItemsHandler: { _, start, end in
                    guard start == oldDate, end == oldDate else { return [] }
                    fetched.value.append(start)
                    return [completedByPartner]
                }
            )
        )
        await manager.setupObserver(
            currentTime: now,
            cohabitantId: inputCohabitantId,
            calendar: .japanese,
            storagePolicy: .premium
        )
        let store = HouseworkListStore(
            houseworkCommandClient: .init(complete: { _, _ in throw DomainError.houseworkChangedByOther }),
            houseworkManager: manager,
            calendar: .japanese
        )

        // Act

        let thrown = await #expect(throws: DomainError.self) {
            try await store.complete(
                target: .makeForTest(id: 1, indexedDate: oldDate),
                reporter: .init(id: "own", userName: "own", cohabitantId: inputCohabitantId),
                executors: [.solo(userId: "own", point: 10)],
                effort: .normal,
                comment: "",
                cohabitantId: inputCohabitantId,
                isRegistered: true,
                step: .board
            )
        }

        // Assert

        #expect(ChangedByOtherResult(error: thrown, fetchedDates: fetched.value) == ChangedByOtherResult(
            error: .houseworkChangedByOther,
            fetchedDates: [oldDate]
        ))
    }

    @Test("家事のリスナーがエラーで終了すると、ロード状態が失敗になる")
    func startObserving_updatesLoadStateToFailed() async {
        // Arrange

        let (stream, streamContinuation) = AsyncThrowingStream<[HouseworkItem], Error>.makeStream()
        let manager = HouseworkManager(
            houseworkClient: .init(
                snapshotListenerHandler: { _, _, _, _ in stream },
                fetchItemsHandler: { _, _, _ in [] }
            )
        )
        let store = HouseworkListStore(houseworkManager: manager)
        await manager.setupObserver(
            currentTime: Date(),
            cohabitantId: inputCohabitantId,
            calendar: .japanese,
            storagePolicy: .premium
        )

        // Act

        streamContinuation.finish(throwing: DomainError.noNetwork)

        // Assert

        // 失敗がManager経由でStoreに届くまで、各タスクに実行機会を与える
        for _ in 0 ..< 100 where store.loadState != .failed(.noNetwork) {
            await Task.yield()
        }
        #expect(store.loadState == .failed(.noNetwork))
    }

}

// MARK: - ふりかえり通知

extension HouseworkListStoreTest {

    @MainActor
    struct DailyCompletionReminderCase {

        private let inputCohabitantId = "cohabitantId"

    }

}

extension HouseworkListStoreTest.DailyCompletionReminderCase {

    @Test("今日完了した家事を受け取ると、今日のふりかえり通知を予約する")
    func startObserving_completedToday_schedulesReminder() async {
        // Arrange

        let now = Date.previewDate(year: 2026, month: 9, day: 25, hour: 10)
        let inputItems = [
            HouseworkItem.makeForTest(
                id: 1,
                indexedDate: .previewDate(year: 2026, month: 9, day: 25),
                state: .completed
            ),
        ]
        let expected = DailyCompletionReminderRequest(
            identifier: "dailyCompletionReminder-2026-9-25",
            fireDateComponents: DateComponents(year: 2026, month: 9, day: 25, hour: 21, minute: 0)
        )
        // Storeの購読開始とフェッチの前後関係に依らず届くよう、リスナーからも同じ家事を流す
        let (stream, streamContinuation) = AsyncThrowingStream<[HouseworkItem], Error>.makeStream()
        let manager = HouseworkManager(
            houseworkClient: .init(
                snapshotListenerHandler: { _, _, _, _ in stream },
                fetchItemsHandler: { _, _, _ in inputItems }
            )
        )

        await confirmation { confirmation in
            let _: Void = await withCheckedContinuation { continuation in
                let store = HouseworkListStore(
                    houseworkManager: manager,
                    dailyCompletionReminderUseCase: .init(
                        client: .init(
                            loadSetting: { .init(isEnabled: true, hour: 21, minute: 0) },
                            schedule: { request in
                                // Assert

                                #expect(request == expected)
                                confirmation()
                                continuation.resume()
                            },
                            cancel: { _ in Issue.record() }
                        )
                    ),
                    calendar: .japanese,
                    now: { now }
                )

                // Act

                Task {
                    _ = store
                    await manager.setupObserver(
                        currentTime: now,
                        cohabitantId: inputCohabitantId,
                        calendar: .japanese,
                        storagePolicy: .premium
                    )
                    streamContinuation.yield(inputItems)
                }
            }
        }
        streamContinuation.finish()
    }

    @Test("今日完了した家事が無ければ、今日のふりかえり通知を取り消す")
    // swiftlint:disable:next function_body_length
    func startObserving_noCompletedToday_cancelsReminder() async {
        // Arrange

        let now = Date.previewDate(year: 2026, month: 9, day: 25, hour: 10)
        let inputItems = [
            HouseworkItem.makeForTest(
                id: 1,
                indexedDate: .previewDate(year: 2026, month: 9, day: 25),
                state: .incomplete
            ),
            HouseworkItem.makeForTest(
                id: 2,
                indexedDate: .previewDate(year: 2026, month: 9, day: 24),
                state: .completed
            ),
        ]
        // Storeの購読開始とフェッチの前後関係に依らず届くよう、リスナーからも同じ家事を流す
        let (stream, streamContinuation) = AsyncThrowingStream<[HouseworkItem], Error>.makeStream()
        let manager = HouseworkManager(
            houseworkClient: .init(
                snapshotListenerHandler: { _, _, _, _ in stream },
                fetchItemsHandler: { _, _, _ in inputItems }
            )
        )

        await confirmation { confirmation in
            let _: Void = await withCheckedContinuation { continuation in
                let store = HouseworkListStore(
                    houseworkManager: manager,
                    dailyCompletionReminderUseCase: .init(
                        client: .init(
                            loadSetting: { .init(isEnabled: true, hour: 21, minute: 0) },
                            schedule: { _ in Issue.record() },
                            cancel: { identifier in
                                // Assert

                                #expect(identifier == "dailyCompletionReminder-2026-9-25")
                                confirmation()
                                continuation.resume()
                            }
                        )
                    ),
                    calendar: .japanese,
                    now: { now }
                )

                // Act

                Task {
                    _ = store
                    await manager.setupObserver(
                        currentTime: now,
                        cohabitantId: inputCohabitantId,
                        calendar: .japanese,
                        storagePolicy: .premium
                    )
                    streamContinuation.yield(inputItems)
                }
            }
        }
        streamContinuation.finish()
    }

}

private struct CompleteResult: Equatable {

    let calls: [[HouseworkCompletionCommand]]
    let donatedTitles: [String]

}

private struct CallResult: Equatable {

    let calls: [String]
    let events: [AnalyticsEvent]

}

private struct AddHelpersCall: Equatable {

    let houseworkId: String
    let executors: [HouseworkExecutor]
    let cohabitantId: String

}

private struct SkipResult: Equatable {

    let calls: [[HouseworkSkipCommand]]
    let events: [AnalyticsEvent]

}

private struct ThanksDonationResult: Equatable {

    let isRecorded: Bool
    let donatedCount: Int

}

private struct ReloadResult: Equatable {

    let fetchedDates: [Date]
    let reflectedItem: HouseworkItem?

}

private struct AddHelpersResult: Equatable {

    let calls: [AddHelpersCall]
    let events: [AnalyticsEvent]

}

private struct ChangedByOtherResult: Equatable {

    let error: DomainError?
    let fetchedDates: [Date]

}

private struct SentSkipResult: Equatable {

    let commands: [HouseworkSkipCommand]
    let expectedStates: [HouseworkState]

}
