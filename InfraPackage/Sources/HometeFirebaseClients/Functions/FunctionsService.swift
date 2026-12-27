//
//  FunctionsService.swift
//

import FirebaseFunctions
import HometeDomain

public enum FunctionsService {

    /// Callable関数を呼ぶ
    ///
    /// 端末がオフラインと分かっていれば、呼ばずに`DomainError.offline`を投げる。アプリから関数を呼ぶところは
    /// すべてここを通るので、呼ぶ側ごとに確かめなくても、タイムアウトや通信のエラーを待たずに「オフラインです」と伝えられる。
    /// 各Clientのエラーの変換は、Functions以外のエラーをそのまま返すので、`DomainError.offline`は呼び出し元まで届く。
    public static func call(_ name: String, parameters: Any? = nil) async throws -> HTTPSCallableResult {
        guard NetworkStatusClient.liveValue.isOnline() else { throw DomainError.offline }

        return try await Functions.functions(region: FunctionsRegion.homete)
            .httpsCallable(name)
            .call(parameters)
    }

}
