//
//  EncouragementDisplayRecordClient+Live.swift
//  InfraPackage
//

import Foundation
import HometeDomain

public extension EncouragementDisplayRecordClient {

    static let liveValue = EncouragementDisplayRecordClient.live(userDefaults: .standard)

    static func live(userDefaults: UserDefaults) -> EncouragementDisplayRecordClient {
        // UserDefaultsはスレッドセーフだが、SDKではSendableになっていないため、クロージャに渡せるようにする
        nonisolated(unsafe) let userDefaults = userDefaults
        return .init(
            loadReceivedThanks: {
                userDefaults.string(forKey: Key.receivedThanks).flatMap(ReceivedThanksDisplayRecord.init(rawValue:))
                    ?? .init()
            },
            saveReceivedThanks: { record in
                userDefaults.set(record.rawValue, forKey: Key.receivedThanks)
            },
            loadPastThanksPrompt: {
                userDefaults.string(forKey: Key.pastThanksPrompt).flatMap(PastThanksPromptDisplayRecord.init(rawValue:))
                    ?? .init()
            },
            savePastThanksPrompt: { record in
                userDefaults.set(record.rawValue, forKey: Key.pastThanksPrompt)
            }
        )
    }

}

private extension EncouragementDisplayRecordClient {

    /// 保存先のキー。`@AppStorage`で読み書きしていた頃と同じキー・同じ形（`rawValue`の文字列）にして、アップデート前の記録を引き継ぐ
    enum Key {

        static let receivedThanks = "receivedThanksDisplayRecord"
        static let pastThanksPrompt = "pastThanksPromptDisplayRecord"

    }

}
