//
//  ScenarioBackend.swift
//  AgentToolsPackage
//

/// シナリオの外部依存（Firestore・Functions・Auth）の向き先（ADR-0081）
public enum ScenarioBackend: String, CaseIterable, Sendable {

    /// Clientの境界の偽物（`FixtureHouseworkBackend`など）。成功・失敗をシナリオで決められる
    case fixture
    /// Firebase Emulator Suiteに向けた本物のClient
    case emulator

}

public extension Scenario {

    /// このシナリオを動かせる向き先
    ///
    /// 書き込みの失敗の注入（`writeFailures`）はfixtureでしか作れないので、失敗を注入するシナリオはfixtureだけで動かす。
    /// Storageを使うシナリオ（プロフィール画像）も、エミュレーターの向き先にStorageが無いのでfixtureだけで動かす
    var supportedBackends: [ScenarioBackend] {
        injectsFailures || usesStorage ? [.fixture] : ScenarioBackend.allCases
    }

    func supports(_ backend: ScenarioBackend) -> Bool {
        supportedBackends.contains(backend)
    }

}
