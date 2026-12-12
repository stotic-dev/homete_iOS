//
//  ScenarioStorage.swift
//  AgentToolsPackage
//

import Foundation
import HometePersistence

/// シナリオの環境ごとに分けた、端末内の保存先（GRDBのDBとUserDefaults）
///
/// 端末内の保存はfixtureにせず、アプリと同じ実装（`HometePersistence`の`AppDatabase`と、各Clientの`live`）に渡して使う（doc/adr/0080）。
/// 端末内の保存を使う画面は、ここの`database`・`userDefaults`からClientを作る。
/// 手放したときに、UserDefaultsのsuiteとDBのファイルを消す。
public final class ScenarioStorage {

    public let database: AppDatabase
    public let userDefaults: UserDefaults
    /// DBのファイル。メモリ上のDBなら`nil`
    public let databaseURL: URL?

    private let suiteName: String

    private init(database: AppDatabase, databaseURL: URL?) {
        let suiteName = "homete-scenario.\(UUID().uuidString)"
        guard let userDefaults = UserDefaults(suiteName: suiteName) else {
            // suiteにできないのはアプリのbundle IDとNSGlobalDomainだけで、UUIDを含む名前は当たらない
            preconditionFailure("UserDefaultsのsuiteを作れません: \(suiteName)")
        }
        self.database = database
        self.userDefaults = userDefaults
        self.databaseURL = databaseURL
        self.suiteName = suiteName
    }

    deinit {
        userDefaults.removePersistentDomain(forName: suiteName)
        if let databaseURL {
            try? FileManager.default.removeItem(at: databaseURL.deletingLastPathComponent())
        }
    }

}

public extension ScenarioStorage {

    /// メモリ上のDBと、使い捨てのsuite。行動テストで、テストごとに保存先を分けるときに使う
    static func inMemory() -> ScenarioStorage {
        ScenarioStorage(database: AppDatabase(location: .inMemory), databaseURL: nil)
    }

    /// 一時ディレクトリに作るDBのファイルと、使い捨てのsuite。
    /// CLIで、動かしている間に中身を`sqlite3`で見られるようにするときに使う
    static func temporaryFile() throws -> ScenarioStorage {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("homete-cli-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("homete.sqlite")
        return ScenarioStorage(database: AppDatabase(location: .file(url)), databaseURL: url)
    }

}
