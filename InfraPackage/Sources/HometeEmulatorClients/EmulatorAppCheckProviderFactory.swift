//
//  EmulatorAppCheckProviderFactory.swift
//  InfraPackage
//

import FirebaseAppCheck
import FirebaseCore
import Foundation

/// エミュレーターに送るApp Checkのトークンを作る
///
/// Functionsのエミュレーターはトークンを検証せず、ヘッダーが無いときだけ拒否する（`enforceAppCheck: true`）。
/// そのため中身はなんでもよく、homete_backendの設定は変えずに済む（ADR-0081）
final class EmulatorAppCheckProviderFactory: NSObject, AppCheckProviderFactory {

    func createProvider(with _: FirebaseApp) -> (any AppCheckProvider)? {
        EmulatorAppCheckProvider()
    }

}

private final class EmulatorAppCheckProvider: NSObject, AppCheckProvider {

    func getToken(completion handler: @escaping (AppCheckToken?, (any Error)?) -> Void) {
        handler(AppCheckToken(token: "emulator-app-check-token", expirationDate: .now.addingTimeInterval(3600)), nil)
    }

}
