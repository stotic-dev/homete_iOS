//
//  HouseworkEntryHistoryClient+Live.swift
//  InfraPackage
//

import Foundation
import HometeDomain

public extension HouseworkEntryHistoryClient {

    static let liveValue = HouseworkEntryHistoryClient.live(database: .shared, userDefaults: .standard)

    /// 渡したDBに読み書きする
    /// - Parameter userDefaults: 旧バージョンが残した履歴を取り込む元
    static func live(database: AppDatabase, userDefaults: UserDefaults) -> HouseworkEntryHistoryClient {
        // UserDefaultsはスレッドセーフだが、SDKではSendableになっていないため、クロージャに渡せるようにする
        nonisolated(unsafe) let userDefaults = userDefaults
        return .init(
            fetch: {
                try await HouseworkEntryHistoryService.fetch(database: database, userDefaults: userDefaults)
            },
            save: { list in
                try await HouseworkEntryHistoryService.save(list, database: database)
            }
        )
    }

}
