//
//  ScenarioEnvironment.swift
//  AgentToolsPackage
//

import HometeIntrospection

/// シナリオのfixture・端末内の保存先と、それを使う`AgentSession`
public struct ScenarioEnvironment {

    public let backend: FixtureHouseworkBackend
    /// 端末内の保存先。環境を手放すまで中身を残す
    public let storage: ScenarioStorage
    public let session: AgentSession

}
