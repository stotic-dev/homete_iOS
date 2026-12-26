//
//  FrequentHouseworkBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// いつもの家事の管理画面のシナリオは、どれもfixtureでしか動かせない（`Scenario.requiresFixture`）。
/// シナリオはStoreの終わらない購読を始めるので、テストの後に片付ける（`.tearsDownScenarios`）
@MainActor
@Suite(.supported(by: .frequentRegistered), .tearsDownScenarios)
struct FrequentHouseworkBehaviorTests {

    @Test("テストの後始末で、シナリオが始めたいつもの家事とカテゴリの購読を解除する")
    func tearDownStopsObserving() async throws {
        // Act

        let (backend, keysWhileObserving) = try await ScenarioTearDownScope.withRegistry {
            let driver = try await settledFrequentDriver(.frequentRegistered)
            let backend = try #require(driver.frequentHouseworkBackend)
            return await (backend, backend.listenerKeys)
        }

        // Assert

        #expect(keysWhileObserving == ["frequentHouseworksListener", "frequentHouseworkCategoriesListener"])
        let keysAfterTearDown = await backend.listenerKeys
        #expect(keysAfterTearDown == [])
    }

    @Test("管理画面を開くと、カテゴリごとのいつもの家事と、無料プランの登録件数を出す")
    func openManagement() async throws {
        // Act

        let driver = try await settledFrequentDriver(.frequentRegistered)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: frequentManagementActions(),
            frequentHousework: registeredFrequentManagement()
        )
        #expect(driver.snapshot == expected)
    }

    @Test("いつもの家事の購読が失敗すると、読み込みに失敗した画面を出し、再読み込みと閉じるだけができる")
    func openLoadFailed() async throws {
        // Act

        let driver = try await settledFrequentDriver(.frequentLoadFails)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: [
                ActionDescriptor(name: "retry", summary: "「再読み込み」を押す"),
                frequentCloseAction,
            ],
            frequentHousework: .init(
                loadState: "failed",
                loadError: "other",
                limit: .init(count: 0, limit: 10, isReached: false),
                canImport: true
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("読み込みに失敗した画面で再読み込みを押すと、いつもの家事を読み込み直して出す")
    func retryAfterLoadFailure() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.frequentLoadFails)

        // Act

        try await driver.performAndSettle("retry")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: frequentManagementActions(),
            frequentHousework: registeredFrequentManagement()
        )
        #expect(driver.snapshot == expected)
    }

    @Test("無料プランの上限に達していると、追加を押しても上限の案内を出し、そこからペイウォールを開ける")
    func addAtLimit() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.frequentLimit)
        try driver.perform("add")

        // Act

        try driver.perform("showPremium")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: [ActionDescriptor(name: "closePaywall", summary: "ペイウォールを閉じる")],
            frequentHousework: .init(
                loadState: "loaded",
                sections: [.init(category: .init(id: "uncategorized"), items: frequentLimitItems())],
                limit: .init(count: 10, limit: 10, isReached: true),
                canImport: true,
                isPresentedPaywall: true
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("削除の書き込みに失敗すると、エラーを出して家事は残り、エラーを閉じることだけができる")
    func deleteFails() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.frequentSaveFailsOnce)

        // Act

        try await driver.performAndSettle("delete", ["id": "futon"])

        // Assert

        var management = registeredFrequentManagement()
        management.error = "noNetwork"
        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: [ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる")],
            frequentHousework: management
        )
        #expect(driver.snapshot == expected)
    }

    @Test("削除に失敗したエラーを閉じてもう一度削除すると、家事が消える")
    func deleteAgainAfterFailure() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.frequentSaveFailsOnce)
        try await driver.performAndSettle("delete", ["id": "futon"])
        try driver.perform("dismissError")

        // Act

        try await driver.performAndSettle("delete", ["id": "futon"])

        // Assert

        var management = registeredFrequentManagement()
        management.sections.removeLast()
        management.limit = .init(count: 3, limit: 10, isReached: false)
        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: frequentManagementActions(),
            frequentHousework: management
        )
        #expect(driver.snapshot == expected)
    }

    @Test("家事の並べ替えで、カテゴリの全部の家事を並べていなければ受け付けない")
    func moveItemsWithPartialIds() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.frequentRegistered)

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("moveItems", ["ids": "folding"])
        }

        // Assert

        let expected = IntrospectionError(
            code: .invalidArguments,
            message: "ids は、並べ替えるまとまりの全部のIDを1回ずつ並べてください（laundry,folding / watering / futon）"
        )
        #expect(error == expected)
    }

}
