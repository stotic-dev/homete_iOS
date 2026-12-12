//
//  NotificationGuideStateClient+Live.swift
//  InfraPackage
//

import Foundation
import HometeDomain

public extension NotificationGuideStateClient {

    static let liveValue = NotificationGuideStateClient.live(userDefaults: .standard)

    static func live(userDefaults: UserDefaults) -> NotificationGuideStateClient {
        // UserDefaultsはスレッドセーフだが、SDKではSendableになっていないため、クロージャに渡せるようにする
        nonisolated(unsafe) let userDefaults = userDefaults
        return .init {
            userDefaults.bool(forKey: Self.hasGuidedOnOnboardingKey)
        } saveHasGuidedOnOnboarding: {
            userDefaults.set($0, forKey: Self.hasGuidedOnOnboardingKey)
        }
    }

}

private extension NotificationGuideStateClient {

    /// 未設定時は`false`が返るため、初回起動は「案内していない」として扱われる
    static let hasGuidedOnOnboardingKey = "hasGuidedNotificationPermissionOnOnboarding"

}
