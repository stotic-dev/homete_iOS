//
//  ThanksLiveActivityPreferenceClient+Live.swift
//  LocalPackage
//

import Foundation
import HometeDomain

public extension ThanksLiveActivityPreferenceClient {

    /// アプリ本体とNotification Service Extensionで共有するlive実装
    /// - Note: Notification Service Extensionがふりかえり通知を予約するときに「受け取れるか」を読むため、App Groupに保存する
    static var liveValue: ThanksLiveActivityPreferenceClient {
        live(appGroupIdentifier: AppGroup.identifier)
    }

    /// 指定したApp GroupのUserDefaultsを使うlive実装
    /// - Parameter appGroupIdentifier: `nil`の場合は`UserDefaults.standard`を使う（拡張とは共有されない）
    static func live(appGroupIdentifier: String?) -> ThanksLiveActivityPreferenceClient {
        .init(
            loadIsEnabled: {
                // 未設定の端末は受け取る設定にする（初期値ON）
                AppGroup.userDefaults(appGroupIdentifier).object(forKey: Self.isEnabledKey) as? Bool ?? true
            },
            saveIsEnabled: { isEnabled in
                AppGroup.userDefaults(appGroupIdentifier).set(isEnabled, forKey: Self.isEnabledKey)
            },
            loadIsReceivable: {
                AppGroup.userDefaults(appGroupIdentifier).bool(forKey: Self.isReceivableKey)
            },
            saveIsReceivable: { isReceivable in
                AppGroup.userDefaults(appGroupIdentifier).set(isReceivable, forKey: Self.isReceivableKey)
            },
            loadMayHaveStoredTokens: {
                AppGroup.userDefaults(appGroupIdentifier).bool(forKey: Self.mayHaveStoredTokensKey)
            },
            saveMayHaveStoredTokens: { mayHaveStoredTokens in
                AppGroup.userDefaults(appGroupIdentifier).set(mayHaveStoredTokens, forKey: Self.mayHaveStoredTokensKey)
            }
        )
    }

}

private extension ThanksLiveActivityPreferenceClient {

    static let isEnabledKey = "thanksLiveActivityIsEnabled"
    static let isReceivableKey = "thanksLiveActivityIsReceivable"
    static let mayHaveStoredTokensKey = "thanksLiveActivityMayHaveStoredTokens"

}
