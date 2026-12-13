//
//  ScreenTutorialStateClient+Live.swift
//  InfraPackage
//

import Foundation
import HometeDomain

public extension ScreenTutorialStateClient {

    static let liveValue = ScreenTutorialStateClient.live(userDefaults: .standard)

    static func live(userDefaults: UserDefaults) -> ScreenTutorialStateClient {
        // UserDefaultsはスレッドセーフだが、SDKではSendableになっていないため、クロージャに渡せるようにする
        nonisolated(unsafe) let userDefaults = userDefaults
        return .init { screen in
            userDefaults.bool(forKey: Self.hasSeenKey(screen))
        } saveHasSeen: { screen, hasSeen in
            userDefaults.set(hasSeen, forKey: Self.hasSeenKey(screen))
        }
    }

}

private extension ScreenTutorialStateClient {

    /// 未設定時は`false`が返るため、アップデート前から使っている既存のユーザーにも一度出る
    static func hasSeenKey(_ screen: ScreenTutorial) -> String {
        "hasSeenScreenTutorial_\(screen.rawValue)"
    }

}
