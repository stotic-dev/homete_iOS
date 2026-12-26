//
//  EmulatorEnvironment.swift
//  InfraPackage
//

import Foundation

/// Firebase Emulator Suiteの向き先（ADR-0081）
///
/// ホストは、`firebase emulators:exec`などが設定するFirebaseの標準の環境変数から読む。
/// 無ければhomete_backendの`firebase.json`のポートを使う。
public struct EmulatorEnvironment: Equatable, Sendable {

    /// エミュレーターのプロジェクトID。`demo-`で始まるIDは本物のプロジェクトにつながらない
    public static let demoProjectId = "demo-homete"

    public let projectId: String
    /// Firestoreのエミュレーターの`ホスト:ポート`
    public let firestoreHost: String
    /// Authのエミュレーターの`ホスト:ポート`
    public let authHost: String
    /// Functionsのエミュレーターの`ホスト:ポート`
    public let functionsHost: String

    public init(
        projectId: String = Self.demoProjectId,
        firestoreHost: String = Self.defaultFirestoreHost,
        authHost: String = Self.defaultAuthHost,
        functionsHost: String = Self.defaultFunctionsHost
    ) {
        self.projectId = projectId
        self.firestoreHost = firestoreHost
        self.authHost = authHost
        self.functionsHost = functionsHost
    }

    /// 環境変数から向き先を作る
    /// - Note: Functionsには、Firebaseの標準の環境変数が無い。`FIREBASE_FUNCTIONS_EMULATOR_HOST`はこのリポジトリで決めた名前
    public init(processEnvironment: [String: String]) {
        self.init(
            firestoreHost: processEnvironment["FIRESTORE_EMULATOR_HOST"] ?? Self.defaultFirestoreHost,
            authHost: processEnvironment["FIREBASE_AUTH_EMULATOR_HOST"] ?? Self.defaultAuthHost,
            functionsHost: processEnvironment["FIREBASE_FUNCTIONS_EMULATOR_HOST"] ?? Self.defaultFunctionsHost
        )
    }

}

public extension EmulatorEnvironment {

    static let defaultFirestoreHost = "127.0.0.1:8080"
    static let defaultAuthHost = "127.0.0.1:9099"
    static let defaultFunctionsHost = "127.0.0.1:5001"

    /// このプロセスの環境変数から作った向き先
    static var current: Self {
        .init(processEnvironment: ProcessInfo.processInfo.environment)
    }

}
