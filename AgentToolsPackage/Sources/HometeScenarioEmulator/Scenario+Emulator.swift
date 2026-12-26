//
//  Scenario+Emulator.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain
import HometeEmulatorClients
import HometeScenarioSupport

public extension Scenario {

    /// このシナリオを、Firebase Emulator Suiteに向けて始める（ADR-0081）
    ///
    /// エミュレーターの中身を消してシード（`makeSeed()`）を入れ、本人としてサインインしてから、
    /// `HometeFirebaseClients`の本物のClientで`AgentSession`を作る。`settle()`はエミュレーターへの書き込みを待ち
    /// （`EmulatorFirebase.waitForSync`）、サーバーの家事が変わっていれば一覧を取り直す（fixtureと同じ）。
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
        // グループのIDはシナリオを始めるたびに変える。前のシナリオの家事・グループで動いているトリガー（家事を作ったときの
        // `sethouseworkexpiredat`のトランザクションなど）が、次のシナリオのシードとぶつからないようにする
        let scenario = inCohabitant("\(Self.cohabitantId)-\(UUID().uuidString)")
        try await scenario.makeSeed().apply(to: firebase.environment)
        try await firebase.signIn(uid: Self.account.id)
        let server = EmulatorScenarioServer(firebase: firebase, cohabitantId: scenario.ownCohabitantId)
        return try await scenario.makeEnvironment(
            storage: storage,
            clients: .init(
                houseworkClient: firebase.houseworkClient,
                houseworkCommandClient: firebase.houseworkCommandClient
            ),
            server: server,
            // シードをFirestoreから読み直したもの。シードと比べると、日時の精度などの違いで書き込みがあったように見えるため
            serverItemsAtStart: server.houseworkItems()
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

    @MainActor
    func waitForSync() async {
        await firebase.waitForSync()
    }

}
