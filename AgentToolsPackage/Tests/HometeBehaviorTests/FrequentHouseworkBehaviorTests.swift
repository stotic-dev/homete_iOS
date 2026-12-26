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
            let driver = try await settledDriver(.frequentRegistered)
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

        let driver = try await settledDriver(.frequentRegistered)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: managementActions(),
            frequentHousework: registeredManagement()
        )
        #expect(driver.snapshot == expected)
    }

    @Test("読み込みに失敗した画面で再読み込みを押すと、いつもの家事を読み込み直して出す")
    func retryAfterLoadFailure() async throws {
        // Arrange

        let driver = try await settledDriver(.frequentLoadFails)
        let failed = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: [
                ActionDescriptor(name: "retry", summary: "「再読み込み」を押す"),
                closeAction,
            ],
            frequentHousework: .init(
                loadState: "failed",
                loadError: "other",
                limit: .init(count: 0, limit: 10, isReached: false),
                canImport: true
            )
        )
        #expect(driver.snapshot == failed)

        // Act

        try await driver.performAndSettle("retry")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: managementActions(),
            frequentHousework: registeredManagement()
        )
        #expect(driver.snapshot == expected)
    }

    @Test("追加のモーダルで新しいカテゴリを作って確定すると、作ったカテゴリに家事が増える")
    func addWithNewCategory() async throws {
        // Arrange

        let driver = try await settledDriver(.frequentRegistered)
        try driver.perform("add")
        try driver.perform("inputTitle", ["title": "窓拭き"])
        try driver.perform("selectPoint", ["point": "30"])
        try await driver.performAndSettle("createCategory", ["name": "窓"])

        // Act

        try await driver.performAndSettle("confirm")

        // Assert

        var management = registeredManagement()
        management.sections.insert(
            .init(category: .init(id: "new-1", name: "窓"), items: [.init(id: "new-2", title: "窓拭き", point: 30)]),
            at: 2
        )
        management.limit = .init(count: 5, limit: 10, isReached: false)
        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: managementActions(),
            frequentHousework: management
        )
        #expect(driver.snapshot == expected)
    }

    @Test("編集のモーダルでメモを書いて確定すると、家事にメモが付く")
    func editMemo() async throws {
        // Arrange

        let driver = try await settledDriver(.frequentRegistered)
        try driver.perform("openHousework", ["id": "futon"])
        try driver.perform("openMemo")
        try driver.perform("inputText", ["text": "晴れの日に"])
        try await driver.performAndSettle("save")

        // Act

        try await driver.performAndSettle("confirm")

        // Assert

        var management = registeredManagement()
        management.sections[2].items[0].memo = .init(text: "晴れの日に")
        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: managementActions(),
            frequentHousework: management
        )
        #expect(driver.snapshot == expected)
    }

    @Test("無料プランの上限に達していると、追加を押しても上限の案内を出し、そこからペイウォールを開ける")
    func addAtLimit() async throws {
        // Arrange

        let driver = try await settledDriver(.frequentLimit)
        try driver.perform("add")

        // Act

        try driver.perform("showPremium")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: [ActionDescriptor(name: "closePaywall", summary: "ペイウォールを閉じる")],
            frequentHousework: .init(
                loadState: "loaded",
                sections: [.init(category: .init(id: "uncategorized"), items: limitItems())],
                limit: .init(count: 10, limit: 10, isReached: true),
                canImport: true,
                isPresentedPaywall: true
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("削除の書き込みに失敗するとエラーを出して家事は残り、閉じてもう一度削除すると消える")
    func deleteFailsOnce() async throws {
        // Arrange

        let driver = try await settledDriver(.frequentSaveFailsOnce)
        try await driver.performAndSettle("delete", ["id": "futon"])
        var failed = registeredManagement()
        failed.error = "noNetwork"
        let failedSnapshot = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: [ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる")],
            frequentHousework: failed
        )
        #expect(driver.snapshot == failedSnapshot)
        try driver.perform("dismissError")

        // Act

        try await driver.performAndSettle("delete", ["id": "futon"])

        // Assert

        var management = registeredManagement()
        management.sections.removeLast()
        management.limit = .init(count: 3, limit: 10, isReached: false)
        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: managementActions(),
            frequentHousework: management
        )
        #expect(driver.snapshot == expected)
    }

    @Test("テンプレートから選んで取り込むと、選んだ家事が「その他」に増える")
    func importFromTemplate() async throws {
        // Arrange

        let driver = try await settledDriver(.frequentNone)
        try driver.perform("import")
        try driver.perform("toggleCandidate", ["title": "料理"])

        // Act

        try await driver.performAndSettle("import")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: managementActions(),
            frequentHousework: .init(
                loadState: "loaded",
                sections: [
                    .init(category: .init(id: "uncategorized"), items: [.init(id: "new-1", title: "料理", point: 30)]),
                ],
                limit: .init(count: 1, limit: 10, isReached: false),
                canImport: true
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("取り込みのシートで、登録済みの候補は選んだ状態で出し、押せない")
    func importRegisteredCandidate() async throws {
        // Arrange

        let driver = try await settledDriver(.frequentRegistered)
        try driver.perform("import")

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("toggleCandidate", ["title": "洗濯"])
        }

        // Assert

        let expectedError = IntrospectionError(
            code: .invalidArguments,
            message: "title 洗濯 の選べる候補はありません（掃除・料理）"
        )
        #expect(error == expectedError)
        var management = registeredManagement()
        management.importer = .init(candidates: [
            .init(title: "洗濯", point: 10, isAlreadyRegistered: true, isChecked: true),
            .init(title: "掃除", point: 20, isAlreadyRegistered: false, isChecked: false),
            .init(title: "料理", point: 30, isAlreadyRegistered: false, isChecked: false),
        ])
        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkImport,
            availableActions: [
                ActionDescriptor(name: "toggleCandidate", summary: "候補を押す（選ぶ・選ぶのをやめる）", arguments: ["title"]),
                ActionDescriptor(name: "close", summary: "閉じるボタンを押す"),
                ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる"),
            ],
            frequentHousework: management
        )
        #expect(driver.snapshot == expected)
    }

    @Test("カテゴリ管理で、同じ名前のカテゴリは追加を決定できず、別の名前なら追加できる")
    func addCategory() async throws {
        // Arrange

        let driver = try await settledDriver(.frequentRegistered)
        try driver.perform("manageCategories")
        try driver.perform("addCategory")
        try driver.perform("inputName", ["name": "庭"])
        #expect(!driver.snapshot.availableActions.map(\ActionDescriptor.name).contains("confirmName"))
        try driver.perform("inputName", ["name": "車"])

        // Act

        try await driver.performAndSettle("confirmName")

        // Assert

        var management = registeredManagement()
        management.category = .init(categories: [.init(id: "garden", name: "庭"), .init(id: "new-1", name: "車")])
        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkCategory,
            availableActions: categoryListActions(),
            frequentHousework: management
        )
        #expect(driver.snapshot == expected)
    }

    @Test("家事の並べ替えで、カテゴリの全部の家事を並べていなければ受け付けない")
    func moveItemsWithPartialIds() async throws {
        // Arrange

        let driver = try await settledDriver(.frequentRegistered)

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

// MARK: - 期待値

private extension FrequentHouseworkBehaviorTests {

    /// シナリオを組み立て、CLIと同じく、画面を開いたときの処理（Storeの購読の開始）が終わるまで待つ
    func settledDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
        let driver = try await BehaviorDriver(scenario)
        await driver.introspector.settle()
        return driver
    }

    var closeAction: ActionDescriptor {
        ActionDescriptor(name: "close", summary: "閉じるボタンを押す")
    }

    func managementActions() -> [ActionDescriptor] {
        [
            ActionDescriptor(name: "add", summary: "「追加」を押す（上限に達していなければ追加のモーダルを出す）"),
            ActionDescriptor(name: "manageCategories", summary: "「⋯」の「カテゴリを管理」を押す（カテゴリ管理を開く）"),
            ActionDescriptor(name: "import", summary: "「テンプレートから取り込む」を押す（取り込みのシートを出す）"),
            ActionDescriptor(name: "openHousework", summary: "家事を押す（編集のモーダルを出す）", arguments: ["id"]),
            ActionDescriptor(name: "delete", summary: "家事をスワイプで削除する", arguments: ["id"]),
            ActionDescriptor(
                name: "moveItems",
                summary: "1つのカテゴリの家事をドラッグで並べ替える（並べ替え後の順に、そのカテゴリの全部の家事のIDをカンマ区切りで）",
                arguments: ["ids"]
            ),
            ActionDescriptor(name: "showPremium", summary: "件数の表示で「上限を増やす」を押す（ペイウォールを出す）"),
            closeAction,
        ]
    }

    func categoryListActions() -> [ActionDescriptor] {
        [
            ActionDescriptor(name: "addCategory", summary: "「カテゴリを追加」を押す（名前のアラートを出す）"),
            ActionDescriptor(name: "renameCategory", summary: "カテゴリを押す（名前の変更のアラートを出す）", arguments: ["id"]),
            ActionDescriptor(name: "deleteCategory", summary: "カテゴリをスワイプで削除する（削除の確認を出す）", arguments: ["id"]),
            ActionDescriptor(
                name: "moveCategories",
                summary: "カテゴリをドラッグで並べ替える（並べ替え後の順に、全部のカテゴリのIDをカンマ区切りで）",
                arguments: ["ids"]
            ),
            ActionDescriptor(name: "back", summary: "戻るボタンを押す（管理画面へ戻る）"),
        ]
    }

    /// `frequent-registered`を開いた直後の管理画面
    func registeredManagement() -> FrequentHouseworkManagementSnapshot {
        .init(
            loadState: "loaded",
            sections: [
                .init(category: .init(id: "preset.laundry"), items: [
                    .init(id: "laundry", title: "洗濯", point: 10),
                    .init(id: "folding", title: "洗濯物をたたむ", point: 20),
                ]),
                .init(
                    category: .init(id: "garden", name: "庭"),
                    items: [.init(id: "watering", title: "水やり", point: 10)]
                ),
                .init(category: .init(id: "uncategorized"), items: [.init(id: "futon", title: "布団干し", point: 30)]),
            ],
            limit: .init(count: 4, limit: 10, isReached: false),
            canImport: true
        )
    }

    /// `frequent-limit`の10件
    func limitItems() -> [FrequentHouseworkItemSnapshot] {
        (1 ... 10).map { .init(id: "item\($0)", title: "家事\($0)", point: 10) }
    }

}
