//
//  Scenario+Emulator.swift
//  AgentToolsPackage
//

import HometeDomain
import HometeEmulatorClients
import HometeScenarioSupport

public extension Scenario {

    /// このシナリオを、Firebase Emulator Suiteに向けて始める（ADR-0081）
    ///
    /// エミュレーターの中身を消してシード（`makeSeed()`）を入れ、本人としてサインインしてから、
    /// `HometeFirebaseClients`の本物のClientで`AgentSession`を作る。`settle()`はエミュレーターへの書き込みと
    /// 購読の反映も待つ（`EmulatorFirebase.waitForSync`）。
    /// fixtureと同じく、家事の購読（`HouseworkManager.setupObserver`）は始めない。サーバーより古い画面から始めるシナリオ
    /// （`completedByPartner`など）があり、購読すると開始時点で画面がサーバーに追いついてしまうため。
    /// - Parameters:
    ///   - storage: 端末内の保存先
    ///   - firebase: エミュレーターに向けたFirebase（`EmulatorFirebase.configure`）
    /// - Precondition: エミュレーターで動かせるシナリオ（`supports(.emulator)`）であること
    @MainActor
    func makeEmulatorEnvironment(
        storage: ScenarioStorage,
        firebase: EmulatorFirebase
    ) async throws -> ScenarioEnvironment {
        precondition(supports(.emulator), "シナリオ\(name)はfixtureでしか動かせない（失敗を注入している）")
        try await makeSeed().apply(to: firebase.environment)
        try await firebase.signIn(uid: Self.account.id)
        return makeEnvironment(
            storage: storage,
            clients: .init(
                houseworkClient: firebase.houseworkClient,
                houseworkCommandClient: firebase.houseworkCommandClient
            ),
            server: EmulatorScenarioServer(firebase: firebase, cohabitantId: Self.cohabitantId),
            makeWaitForBackend: { _ in { await firebase.waitForSync() } }
        )
    }

}

/// エミュレーターのFirestoreに保存されている家事を読む
private struct EmulatorScenarioServer: ScenarioServer {

    let firebase: EmulatorFirebase
    let cohabitantId: String

    func houseworkItems() async throws -> [HouseworkItem] {
        try await firebase.houseworkItems(cohabitantId: cohabitantId)
    }

}
