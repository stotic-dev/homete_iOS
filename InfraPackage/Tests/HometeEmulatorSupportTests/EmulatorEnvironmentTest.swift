//
//  EmulatorEnvironmentTest.swift
//  InfraPackage
//

import HometeEmulatorSupport
import Testing

/// エミュレーターの向き先を環境変数から読む
struct EmulatorEnvironmentTest {

    @Test("Firebaseの標準の環境変数からホストを読む")
    func readsHostsFromEnvironment() {
        // Act

        let actual = EmulatorEnvironment(processEnvironment: [
            "FIRESTORE_EMULATOR_HOST": "localhost:18080",
            "FIREBASE_AUTH_EMULATOR_HOST": "localhost:19099",
            "FIREBASE_FUNCTIONS_EMULATOR_HOST": "localhost:15001",
        ])

        // Assert

        let expected = EmulatorEnvironment(
            projectId: "demo-homete",
            firestoreHost: "localhost:18080",
            authHost: "localhost:19099",
            functionsHost: "localhost:15001"
        )
        #expect(actual == expected)
    }

    @Test("環境変数が無ければ、homete_backendのfirebase.jsonのポートを使う")
    func fallsBackToDefaultPorts() {
        // Act

        let actual = EmulatorEnvironment(processEnvironment: [:])

        // Assert

        let expected = EmulatorEnvironment(
            projectId: "demo-homete",
            firestoreHost: "127.0.0.1:8080",
            authHost: "127.0.0.1:9099",
            functionsHost: "127.0.0.1:5001"
        )
        #expect(actual == expected)
    }

}
