//
//  HouseworkEntryHistoryClientTest.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometePersistence
import Testing

enum HouseworkEntryHistoryClientTest {

    struct SaveCase {}
    struct LegacyImportCase {}
    struct LocationCase {}

}

extension HouseworkEntryHistoryClientTest.SaveCase {

    @Test("保存した入力履歴を、保存した並び順で読み出す")
    func fetchSavedList() async throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let client = HouseworkEntryHistoryClient.live(
            database: AppDatabase(location: .inMemory),
            userDefaults: defaults.userDefaults
        )
        let list = HouseworkHistoryList(items: [
            .init(title: "料理", point: 30),
            .init(title: "洗濯", point: 10),
        ])
        try await client.save(list)

        // Act

        let actual = try await client.fetch()

        // Assert

        #expect(actual == list)
    }

    @Test("保存し直すと、前の履歴にあって新しい履歴に無い家事を消し、残る家事は新しいポイントと並び順にする")
    func saveReplacesPreviousList() async throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let client = HouseworkEntryHistoryClient.live(
            database: AppDatabase(location: .inMemory),
            userDefaults: defaults.userDefaults
        )
        try await client.save(.init(items: [
            .init(title: "洗濯", point: 10),
            .init(title: "掃除", point: 20),
        ]))
        try await client.save(.init(items: [
            .init(title: "料理", point: 30),
            .init(title: "洗濯", point: 15),
        ]))

        // Act

        let actual = try await client.fetch()

        // Assert

        let expected = HouseworkHistoryList(items: [
            .init(title: "料理", point: 30),
            .init(title: "洗濯", point: 15),
        ])
        #expect(actual == expected)
    }

}

extension HouseworkEntryHistoryClientTest.LegacyImportCase {

    @Test("旧バージョンがUserDefaultsに残した履歴を、重複を落としてポイント10で取り込む")
    func importLegacyHistory() async throws {
        // Arrange

        let defaults = try TestUserDefaults()
        defaults.userDefaults.set(#"{"items":["洗濯","掃除","洗濯"]}"#, forKey: "houseworkEntryHistoryList")
        let client = HouseworkEntryHistoryClient.live(
            database: AppDatabase(location: .inMemory),
            userDefaults: defaults.userDefaults
        )

        // Act

        let actual = try await client.fetch()

        // Assert

        let expected = HouseworkHistoryList(items: [
            .init(title: "洗濯", point: 10),
            .init(title: "掃除", point: 10),
        ])
        #expect(actual == expected)
    }

    @Test("旧バージョンの履歴を取り込んだら、UserDefaultsから消す")
    func removeLegacyHistoryAfterImport() async throws {
        // Arrange

        let defaults = try TestUserDefaults()
        defaults.userDefaults.set(#"{"items":["洗濯"]}"#, forKey: "houseworkEntryHistoryList")
        let client = HouseworkEntryHistoryClient.live(
            database: AppDatabase(location: .inMemory),
            userDefaults: defaults.userDefaults
        )

        // Act

        _ = try await client.fetch()

        // Assert

        #expect(defaults.userDefaults.string(forKey: "houseworkEntryHistoryList") == nil)
    }

    @Test("DBに履歴が既にあれば、旧バージョンの履歴は取り込まない")
    func skipImportWhenDatabaseHasHistory() async throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let client = HouseworkEntryHistoryClient.live(
            database: AppDatabase(location: .inMemory),
            userDefaults: defaults.userDefaults
        )
        try await client.save(.init(items: [.init(title: "料理", point: 30)]))
        defaults.userDefaults.set(#"{"items":["洗濯"]}"#, forKey: "houseworkEntryHistoryList")

        // Act

        let actual = try await client.fetch()

        // Assert

        #expect(actual == HouseworkHistoryList(items: [.init(title: "料理", point: 30)]))
    }

}

extension HouseworkEntryHistoryClientTest.LocationCase {

    @Test("メモリ上のDBはインスタンスごとに分かれ、別のDBに保存した履歴は読めない")
    func inMemoryDatabasesAreIsolated() async throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let saving = HouseworkEntryHistoryClient.live(
            database: AppDatabase(location: .inMemory),
            userDefaults: defaults.userDefaults
        )
        let reading = HouseworkEntryHistoryClient.live(
            database: AppDatabase(location: .inMemory),
            userDefaults: defaults.userDefaults
        )
        try await saving.save(.init(items: [.init(title: "掃除", point: 20)]))

        // Act

        let actual = try await reading.fetch()

        // Assert

        #expect(actual == HouseworkHistoryList(items: []))
    }

    @Test("指定したファイルのDBに保存した履歴は、同じファイルを開き直しても読める")
    func fileDatabasePersists() async throws {
        // Arrange

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HometePersistenceTests.\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("homete.sqlite")
        let defaults = try TestUserDefaults()
        let list = HouseworkHistoryList(items: [.init(title: "掃除", point: 20)])
        let saving = HouseworkEntryHistoryClient.live(
            database: AppDatabase(location: .file(url)),
            userDefaults: defaults.userDefaults
        )
        try await saving.save(list)
        let reopened = HouseworkEntryHistoryClient.live(
            database: AppDatabase(location: .file(url)),
            userDefaults: defaults.userDefaults
        )

        // Act

        let actual = try await reopened.fetch()

        // Assert

        #expect(actual == list)
    }

}
