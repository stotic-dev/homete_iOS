//
//  ScenarioStorageTests.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain
import HometePersistence
import HometeScenarioSupport
import Testing

/// シナリオの端末内の保存先（本物のGRDB・UserDefaultsを、環境ごとに分けて使う）
struct ScenarioStorageTests {

    private let history = HouseworkHistoryList(items: [.init(title: "洗濯", point: 10)])

    @Test("環境ごとに保存先が分かれ、ほかの環境で保存したものは読めない")
    func isolatedPerEnvironment() async throws {
        // Arrange

        let storage = ScenarioStorage.inMemory()
        let other = ScenarioStorage.inMemory()
        let saved = HouseworkEntryHistoryClient.live(database: storage.database, userDefaults: storage.userDefaults)
        let otherHistory = HouseworkEntryHistoryClient.live(database: other.database, userDefaults: other.userDefaults)
        let savedTutorial = ScreenTutorialStateClient.live(userDefaults: storage.userDefaults)
        let otherTutorial = ScreenTutorialStateClient.live(userDefaults: other.userDefaults)

        // Act

        try await saved.save(history)
        await savedTutorial.saveHasSeen(.registerHousework, true)

        // Assert

        #expect(try await saved.fetch() == history)
        #expect(try await otherHistory.fetch() == HouseworkHistoryList(items: []))
        #expect(await savedTutorial.loadHasSeen(.registerHousework))
        #expect(await !otherTutorial.loadHasSeen(.registerHousework))
    }

    @Test("CLIの一時ファイルのDBは、保存先を手放すと消える")
    func temporaryFileIsRemoved() async throws {
        // Arrange

        var storage: ScenarioStorage? = try ScenarioStorage.temporaryFile()
        let databaseURL = try #require(storage?.databaseURL)
        let client = try HouseworkEntryHistoryClient.live(
            database: #require(storage?.database),
            userDefaults: #require(storage?.userDefaults)
        )
        try await client.save(history)
        #expect(FileManager.default.fileExists(atPath: databaseURL.path))

        // Act

        storage = nil

        // Assert

        #expect(!FileManager.default.fileExists(atPath: databaseURL.deletingLastPathComponent().path))
    }

}
