//
//  RegistrationTutorialStateClient+Live.swift
//  InfraPackage
//

import Foundation
import HometeDomain

public extension RegistrationTutorialStateClient {

    static let liveValue = RegistrationTutorialStateClient.live(userDefaults: .standard)

    static func live(userDefaults: UserDefaults) -> RegistrationTutorialStateClient {
        // UserDefaultsはスレッドセーフだが、SDKではSendableになっていないため、クロージャに渡せるようにする
        nonisolated(unsafe) let userDefaults = userDefaults
        return .init {
            userDefaults.bool(forKey: Self.isPendingKey)
        } saveIsPending: {
            userDefaults.set($0, forKey: Self.isPendingKey)
        }
    }

}

private extension RegistrationTutorialStateClient {

    /// 未設定時は`false`が返るため、グループ登録を経ていない既存のユーザーにはチュートリアルが出ない
    static let isPendingKey = "isPendingRegistrationTutorial"

}
