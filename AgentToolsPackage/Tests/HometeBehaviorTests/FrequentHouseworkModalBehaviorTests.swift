//
//  FrequentHouseworkModalBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// いつもの家事の管理画面から開く、追加・編集のモーダル・取り込みのシート・カテゴリ管理。
/// 管理画面のシナリオと同じく、fixtureだけで動かし、テストの後に購読を片付ける
@MainActor
@Suite(.supported(by: .frequentRegistered), .tearsDownScenarios)
struct FrequentHouseworkModalBehaviorTests {

    @Test("追加のモーダルで新しいカテゴリを作って確定すると、作ったカテゴリに家事が増える")
    func addWithNewCategory() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.frequentRegistered)
        try driver.perform("add")
        try driver.perform("inputTitle", ["title": "窓拭き"])
        try driver.perform("selectPoint", ["point": "30"])
        try await driver.performAndSettle("createCategory", ["name": "窓"])

        // Act

        try await driver.performAndSettle("confirm")

        // Assert

        var management = registeredFrequentManagement()
        management.sections.insert(
            .init(category: .init(id: "new-1", name: "窓"), items: [.init(id: "new-2", title: "窓拭き", point: 30)]),
            at: 2
        )
        management.limit = .init(count: 5, limit: 10, isReached: false)
        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: frequentManagementActions(),
            frequentHousework: management
        )
        #expect(driver.snapshot == expected)
    }

    @Test("編集のモーダルでメモを書いて確定すると、家事にメモが付く")
    func editMemo() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.frequentRegistered)
        try driver.perform("openHousework", ["id": "futon"])
        try driver.perform("openMemo")
        try driver.perform("inputText", ["text": "晴れの日に"])
        try await driver.performAndSettle("save")

        // Act

        try await driver.performAndSettle("confirm")

        // Assert

        var management = registeredFrequentManagement()
        management.sections[2].items[0].memo = .init(text: "晴れの日に")
        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: frequentManagementActions(),
            frequentHousework: management
        )
        #expect(driver.snapshot == expected)
    }

    @Test("テンプレートから選んで取り込むと、選んだ家事が「その他」に増える")
    func importFromTemplate() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.frequentNone)
        try driver.perform("import")
        try driver.perform("toggleCandidate", ["title": "料理"])

        // Act

        try await driver.performAndSettle("import")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkManagement,
            availableActions: frequentManagementActions(),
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

        let driver = try await settledFrequentDriver(.frequentRegistered)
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
        var management = registeredFrequentManagement()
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

    @Test("カテゴリ管理で、すでにあるカテゴリと同じ名前を入力すると、重複の判定を出し、決定できない")
    func inputDuplicatedCategoryName() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.frequentRegistered)
        try driver.perform("manageCategories")
        try driver.perform("addCategory")

        // Act

        try driver.perform("inputName", ["name": "庭"])

        // Assert

        var management = registeredFrequentManagement()
        management.category = .init(
            categories: [.init(id: "garden", name: "庭")],
            nameAlert: "create",
            editingName: "庭",
            nameValidation: "duplicatedName"
        )
        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkCategory,
            availableActions: [
                ActionDescriptor(
                    name: "inputName",
                    summary: "カテゴリの名前を入力する（入力欄の内容を置き換える）",
                    arguments: ["name"]
                ),
                ActionDescriptor(name: "cancelName", summary: "名前のアラートで「キャンセル」を押す"),
            ],
            frequentHousework: management
        )
        #expect(driver.snapshot == expected)
    }

    @Test("カテゴリ管理で、新しい名前を入力して決定すると、カテゴリが増える")
    func addCategory() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.frequentRegistered)
        try driver.perform("manageCategories")
        try driver.perform("addCategory")
        try driver.perform("inputName", ["name": "車"])

        // Act

        try await driver.performAndSettle("confirmName")

        // Assert

        var management = registeredFrequentManagement()
        management.category = .init(categories: [.init(id: "garden", name: "庭"), .init(id: "new-1", name: "車")])
        let expected = AppSnapshot(
            currentScreen: .frequentHouseworkCategory,
            availableActions: frequentCategoryListActions(),
            frequentHousework: management
        )
        #expect(driver.snapshot == expected)
    }

}
