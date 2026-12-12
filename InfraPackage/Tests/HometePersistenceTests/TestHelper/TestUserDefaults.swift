//
//  TestUserDefaults.swift
//  InfraPackage
//

import Foundation
import Testing

/// テストごとに分けたUserDefaultsのsuite。テストが終わって手放されたときに中身を消す
final class TestUserDefaults {

    let userDefaults: UserDefaults
    private let suiteName = "HometePersistenceTests.\(UUID().uuidString)"

    init() throws {
        userDefaults = try #require(UserDefaults(suiteName: suiteName))
    }

    deinit {
        userDefaults.removePersistentDomain(forName: suiteName)
    }

}
