//
//  FrequentHouseworkExpectations.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport

// いつもの家事の行動テストで使う、シナリオの組み立てと期待値

/// シナリオを組み立て、CLIと同じく、画面を開いたときの処理（Storeの購読の開始）が終わるまで待つ
@MainActor
func settledFrequentDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
    let driver = try await BehaviorDriver(scenario)
    await driver.introspector.settle()
    return driver
}

var frequentCloseAction: ActionDescriptor {
    ActionDescriptor(name: "close", summary: "閉じるボタンを押す")
}

func frequentManagementActions() -> [ActionDescriptor] {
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
        frequentCloseAction,
    ]
}

func frequentCategoryListActions() -> [ActionDescriptor] {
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
func registeredFrequentManagement() -> FrequentHouseworkManagementSnapshot {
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
func frequentLimitItems() -> [FrequentHouseworkItemSnapshot] {
    (1 ... 10).map { .init(id: "item\($0)", title: "家事\($0)", point: 10) }
}
