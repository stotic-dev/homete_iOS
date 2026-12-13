//
//  AppReviewStateClient+Live.swift
//  InfraPackage
//

import Foundation
import HometeDomain

public extension AppReviewStateClient {

    static let liveValue = AppReviewStateClient.live(userDefaults: .standard)

    static func live(userDefaults: UserDefaults) -> AppReviewStateClient {
        // UserDefaultsはスレッドセーフだが、SDKではSendableになっていないため、クロージャに渡せるようにする
        nonisolated(unsafe) let userDefaults = userDefaults
        return .init {
            guard let data = userDefaults.data(forKey: Self.stateKey) else { return nil }

            do {
                return try JSONDecoder().decode(AppReviewState.self, from: data)
            } catch {
                print("failed to decode app review state: \(error)")
                return nil
            }
        } save: { state in
            do {
                let data = try JSONEncoder().encode(state)
                userDefaults.set(data, forKey: Self.stateKey)
            } catch {
                print("failed to encode app review state: \(error)")
            }
        }
    }

}

private extension AppReviewStateClient {

    static let stateKey = "appReviewState"

}
