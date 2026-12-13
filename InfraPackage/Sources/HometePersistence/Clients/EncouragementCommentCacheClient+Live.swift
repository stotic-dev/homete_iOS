//
//  EncouragementCommentCacheClient+Live.swift
//  InfraPackage
//

import Foundation
import HometeDomain

public extension EncouragementCommentCacheClient {

    static let liveValue = EncouragementCommentCacheClient.live(userDefaults: .standard)

    /// 1件だけを`UserDefaults`にJSONで保存する
    ///
    /// 読み出せない（形式が変わった・壊れた）場合は保存していないものとして扱い、次の節目で生成し直す。
    static func live(userDefaults: UserDefaults) -> EncouragementCommentCacheClient {
        // UserDefaultsはスレッドセーフだが、SDKではSendableになっていないため、クロージャに渡せるようにする
        nonisolated(unsafe) let userDefaults = userDefaults
        return .init(
            load: {
                guard let data = userDefaults.data(forKey: cacheKey) else { return nil }

                return try? JSONDecoder().decode(EncouragementCommentCache.self, from: data)
            },
            save: { cache in
                guard let data = try? JSONEncoder().encode(cache) else { return }

                userDefaults.set(data, forKey: cacheKey)
            }
        )
    }

}

private extension EncouragementCommentCacheClient {

    static let cacheKey = "encouragementCommentCache"

}
