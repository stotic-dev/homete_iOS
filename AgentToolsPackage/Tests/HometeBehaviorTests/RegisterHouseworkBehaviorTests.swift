//
//  RegisterHouseworkBehaviorTests.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain
import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事の登録シートのシナリオは、いつもの家事のClientをfixtureにしか向けていないので、fixtureでしか動かせない（`Scenario.requiresFixture`）。
/// シナリオはいつもの家事のStoreの終わらない購読を始めるので、テストの後に片付ける（`.tearsDownScenarios`）
@MainActor
@Suite(.supported(by: .register), .tearsDownScenarios)
struct RegisterHouseworkBehaviorTests {

    @Test("テストの後始末で、シナリオが始めたいつもの家事の購読を解除する")
    func tearDownStopsObserving() async throws {
        // Act

        let (backend, keysWhileObserving) = try await ScenarioTearDownScope.withRegistry {
            let driver = try await settledFrequentDriver(.register)
            let backend = try #require(driver.frequentHouseworkBackend)
            return await (backend, backend.listenerKeys)
        }

        // Assert

        #expect(keysWhileObserving == ["frequentHouseworksListener", "frequentHouseworkCategoriesListener"])
        let keysAfterTearDown = await backend.listenerKeys
        #expect(keysAfterTearDown == [])
    }

    @Test("登録シートを開くと、いつもの家事があるので「いつもの家事」タブで始まり、入力履歴を読む")
    func openRegister() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.register)

        // Act

        try await driver.performAndSettle("openRegister")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .registerHousework,
            availableActions: [registerSelectTabAction()] + registerFrequentTabActions() + [
                registerCancelAction,
                registerDismissAction,
            ],
            registerHouseworkHost: .init(),
            registerHousework: .init(
                selectedTab: "frequent",
                frequentSections: registerFrequentSections,
                categories: registerCategories,
                history: [.init(title: "ゴミ出し", point: 5)],
                requestCandidateIds: ["partner"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("いつもの家事を選び、入力履歴から入力した家事をいつもの家事にも保存して登録すると、今日の家事として書き込み、シートを閉じる")
    func registerFrequentAndManual() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.register)
        try await driver.performAndSettle("openRegister")
        try driver.perform("toggleFrequent", ["id": "laundry"])
        try driver.perform("selectTab", ["tab": "manual"])
        try await driver.performAndSettle("useHistory", ["title": "ゴミ出し"])
        try driver.perform("toggleSaveAsFrequent")

        // Act

        try await driver.performAndSettle("register")

        // Assert

        let actual = try await RegisterResult(
            snapshot: driver.snapshot,
            serverItems: driver.serverItems(),
            frequentItems: driver.frequentHouseworkBackend?.items ?? []
        )
        let expected = RegisterResult(
            snapshot: registerHostSnapshot(lastOutcome: "registered"),
            serverItems: [
                registeredItem(id: "id-1", title: "洗濯", point: 10),
                registeredItem(id: "id-2", title: "ゴミ出し", point: 5),
            ],
            frequentItems: [
                registerFrequentItem("laundry", "洗濯", 10, sortOrder: 0),
                registerFrequentItem("bath", "風呂掃除", 20, sortOrder: 1),
                registerFrequentItem("frequent-1", "ゴミ出し", 5, sortOrder: 2),
            ]
        )
        #expect(actual == expected)
    }

    @Test("「続けて入力する」で積んだ家事は、登録予定の一覧から取り消せる")
    func removeQueuedEntry() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.register)
        try await driver.performAndSettle("openRegister")
        try driver.perform("selectTab", ["tab": "manual"])
        try driver.perform("inputTitle", ["title": "皿洗い"])
        try driver.perform("queue")
        try driver.perform("inputTitle", ["title": "掃除機"])
        try driver.perform("showPending")

        // Act

        try driver.perform("removePending", ["id": "queued:id-1"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .registerHousework,
            availableActions: [
                ActionDescriptor(
                    name: "removePending",
                    summary: "登録予定の一覧で、家事を取り消す（pendingEntriesのid）",
                    arguments: ["id"]
                ),
                ActionDescriptor(name: "close", summary: "登録予定の一覧を閉じる"),
            ],
            registerHouseworkHost: .init(),
            registerHousework: .init(
                selectedTab: "manual",
                frequentSections: registerFrequentSections,
                categories: registerCategories,
                input: .init(title: "掃除機"),
                pendingEntries: [.init(id: "editing", title: "掃除機", point: 10)],
                history: [.init(title: "ゴミ出し", point: 5)],
                canQueue: true,
                canRegister: true,
                requestCandidateIds: ["partner"],
                presentation: "pendingEntries"
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("登録予定の最後の1件を取り消すと、一覧は空のまま残り、閉じる操作だけが並ぶ")
    func removeLastPendingEntry() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.register)
        try await driver.performAndSettle("openRegister")
        try driver.perform("toggleFrequent", ["id": "laundry"])
        try driver.perform("showPending")

        // Act

        try driver.perform("removePending", ["id": "frequent:laundry"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .registerHousework,
            availableActions: [ActionDescriptor(name: "close", summary: "登録予定の一覧を閉じる")],
            registerHouseworkHost: .init(),
            registerHousework: .init(
                selectedTab: "frequent",
                frequentSections: registerFrequentSections,
                categories: registerCategories,
                input: .init(),
                pendingEntries: [],
                history: [.init(title: "ゴミ出し", point: 5)],
                requestCandidateIds: ["partner"],
                presentation: "pendingEntries"
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("入力していると、閉じるボタンで破棄の確認を出し、「破棄する」で書き込まずに閉じる")
    func cancelWithInput() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.register)
        try await driver.performAndSettle("openRegister")
        try driver.perform("toggleFrequent", ["id": "bath"])
        try driver.perform("cancel")
        let confirmActions = driver.snapshot.availableActions

        // Act

        try await driver.performAndSettle("confirmDiscard")

        // Assert

        let actual = try await CancelResult(
            confirmActions: confirmActions,
            snapshot: driver.snapshot,
            serverItems: driver.serverItems()
        )
        let expected = CancelResult(
            confirmActions: [
                ActionDescriptor(name: "confirmDiscard", summary: "破棄の確認で「破棄する」を押す"),
                ActionDescriptor(name: "cancelDiscard", summary: "破棄の確認で「入力を続ける」を押す"),
            ],
            snapshot: registerHostSnapshot(lastOutcome: "cancelled"),
            serverItems: []
        )
        #expect(actual == expected)
    }

    @Test("登録に失敗すると、登録予定を残したままエラーを出し、閉じてからもう一度登録できる")
    func registerFailsOnce() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.registerFailsOnce)
        try await driver.performAndSettle("openRegister")
        try driver.perform("toggleFrequent", ["id": "laundry"])
        try await driver.performAndSettle("register")
        let failed = driver.snapshot
        try driver.perform("dismissError")

        // Act

        try await driver.performAndSettle("register")

        // Assert

        let expectedFailed = AppSnapshot(
            currentScreen: .registerHousework,
            availableActions: [ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる")],
            registerHouseworkHost: .init(),
            registerHousework: .init(
                selectedTab: "frequent",
                frequentSections: registerFrequentSections,
                selectedFrequentItemIds: ["laundry"],
                categories: registerCategories,
                pendingEntries: [.init(id: "frequent:laundry", title: "洗濯", point: 10)],
                history: [.init(title: "ゴミ出し", point: 5)],
                canRegister: true,
                requestCandidateIds: ["partner"],
                error: "noNetwork"
            )
        )
        let actual = try await RetryResult(failed: failed, retried: driver.snapshot, serverItems: driver.serverItems())
        let expected = RetryResult(
            failed: expectedFailed,
            retried: registerHostSnapshot(lastOutcome: "registered"),
            serverItems: [registeredItem(id: "id-2", title: "洗濯", point: 10)]
        )
        #expect(actual == expected)
    }

    @Test("いつもの家事への保存だけ失敗すると、保存できなかったことを伝え、「OK」で登録した結果として閉じる")
    func frequentSaveFails() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.registerFrequentSaveFails)
        try await driver.performAndSettle("openRegister")
        try driver.perform("selectTab", ["tab": "manual"])
        try driver.perform("inputTitle", ["title": "皿洗い"])
        try driver.perform("toggleSaveAsFrequent")
        try await driver.performAndSettle("register")
        let alertActions = driver.snapshot.availableActions

        // Act

        try driver.perform("closeAlert")

        // Assert

        let actual = try await FrequentSaveFailedResult(
            alertActions: alertActions,
            snapshot: driver.snapshot,
            serverItems: driver.serverItems()
        )
        let expected = FrequentSaveFailedResult(
            alertActions: [
                ActionDescriptor(name: "closeAlert", summary: "いつもの家事に保存できなかったことを伝えるアラートで「OK」を押す"),
            ],
            snapshot: registerHostSnapshot(lastOutcome: "registered"),
            serverItems: [registeredItem(id: "id-1", title: "皿洗い", point: 10)]
        )
        #expect(actual == expected)
    }

}

private extension RegisterHouseworkBehaviorTests {

    /// シナリオの今日（2026/1/1 0:00 JST）
    var today: Date {
        Date(timeIntervalSince1970: 1_767_193_200)
    }

    /// シナリオの現在日時（2026/1/1 12:00 JST）
    var now: Date {
        Date(timeIntervalSince1970: 1_767_236_400)
    }

    /// 今日の家事として登録した家事。作成日時はシナリオの現在日時になる
    func registeredItem(id: String, title: String, point: Int) -> HouseworkItem {
        HouseworkItem(
            id: id,
            indexedDate: .init(value: today),
            title: title,
            point: point,
            state: .incomplete,
            executors: [],
            effort: .normal,
            executedAt: nil,
            templateHouseworkItemId: nil,
            createdAt: now
        )
    }

    func registerFrequentItem(_ id: String, _ title: String, _ point: Int, sortOrder: Int) -> FrequentHouseworkItem {
        .init(
            id: id,
            title: title,
            point: point,
            categoryId: nil,
            sortOrder: sortOrder,
            createdAt: now,
            updatedAt: now
        )
    }

    struct RegisterResult: Equatable {

        let snapshot: AppSnapshot
        let serverItems: [HouseworkItem]
        /// いつもの家事の保存先にある家事
        let frequentItems: [FrequentHouseworkItem]

    }

    struct CancelResult: Equatable {

        let confirmActions: [ActionDescriptor]
        let snapshot: AppSnapshot
        let serverItems: [HouseworkItem]

    }

    struct RetryResult: Equatable {

        let failed: AppSnapshot
        let retried: AppSnapshot
        let serverItems: [HouseworkItem]

    }

    struct FrequentSaveFailedResult: Equatable {

        let alertActions: [ActionDescriptor]
        let snapshot: AppSnapshot
        let serverItems: [HouseworkItem]

    }

}
