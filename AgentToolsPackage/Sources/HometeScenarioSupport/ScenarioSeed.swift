//
//  ScenarioSeed.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain
import HometeEmulatorSupport

/// シナリオをエミュレーターで動かすときに、始める前に入れておくユーザーとドキュメント
///
/// fixtureと同じシナリオの定義（メンバー・サーバーに保存されている家事）から作る（ADR-0081）。
public struct ScenarioSeed: Equatable, Sendable {

    /// Authに作るユーザー（uidはシナリオのメンバーのID）
    public let users: [EmulatorUser]
    /// Firestoreに書くドキュメント
    public let documents: [EmulatorDocument]

    public init(users: [EmulatorUser], documents: [EmulatorDocument]) {
        self.users = users
        self.documents = documents
    }

    /// エミュレーターの中身を消してから、ユーザーとドキュメントを入れ、Functionsが家事に保持期限（`expiredAt`）を付けるまで待つ
    ///
    /// 家事を作ると、Functionsの`sethouseworkexpiredat`が家事・グループ・メンバーのAccountをトランザクションで読んで
    /// `expiredAt`を付ける。付け終わる前にシナリオを進めると、そのトランザクションが次のシナリオのシード（同じAccountに書く）と
    /// ぶつかり、`Transaction lock timeout`になる。付くまで待ち、`expiredAtTimeout`を過ぎても付かなければ失敗にする（ADR-0081）
    public func apply(to environment: EmulatorEnvironment, expiredAtTimeout: Duration = .seconds(20)) async throws {
        let auth = AuthEmulator(environment: environment)
        let firestore = FirestoreEmulator(environment: environment)
        try await auth.clear()
        try await firestore.clear()
        for user in users {
            try await auth.createUser(user)
        }
        try await firestore.write(documents)
        try await waitForExpiredAt(firestore: firestore, timeout: expiredAtTimeout)
    }

}

/// シードを入れられなかった
public enum ScenarioSeedError: Error, Equatable {

    /// 待っても、Functionsが家事に保持期限（`expiredAt`）を付けなかった
    case expiredAtNotSet(paths: [String])

}

private extension ScenarioSeed {

    func waitForExpiredAt(firestore: FirestoreEmulator, timeout: Duration) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        var pending = documents.map(\.path).filter(SeedPath.isHousework)
        while true {
            var stillPending: [String] = []
            for path in pending {
                let document = try await firestore.document(at: path)
                guard document?.fields["expiredAt"] == nil else { continue }
                stillPending.append(path)
            }
            pending = stillPending
            if pending.isEmpty {
                return
            }
            guard clock.now < deadline else {
                throw ScenarioSeedError.expiredAtNotSet(paths: pending)
            }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

}

public extension Scenario {

    /// エミュレーターに入れておくユーザーとドキュメント
    func makeSeed() throws -> ScenarioSeed {
        let today = Self.startOfToday
        let cohabitantId = ownCohabitantId
        let members = Self.members.value
        let accounts = members.map { member in
            Account(
                id: member.id,
                userName: member.userName,
                cohabitantId: cohabitantId,
                profileImageStoragePath: member.profileImageStoragePath
            )
        }
        let cohabitant = CohabitantData(id: cohabitantId, members: members.map(\.id))
        let documents = try accounts.map { try EmulatorDocument(path: SeedPath.account($0.id), encoding: $0) }
            + [EmulatorDocument(path: SeedPath.cohabitant(cohabitantId), encoding: cohabitant)]
            + storedItems(today: today).map { item in
                try EmulatorDocument(path: SeedPath.housework(cohabitantId: cohabitantId, id: item.id), encoding: item)
            }
        return ScenarioSeed(
            users: members.map { EmulatorUser(uid: $0.id, displayName: $0.userName) },
            documents: documents
        )
    }

}

public extension Scenario {

    /// 本人が`cohabitantId`のグループに入っている、同じシナリオ
    ///
    /// エミュレーターでは、シナリオを始めるたびにグループのIDを変える（`makeEmulatorEnvironment`）。画面の出力（JSON）に
    /// グループのIDは出ないので、fixtureと同じ出力になる。メンバー・家事のIDは変えない
    func inCohabitant(_ cohabitantId: String) -> Scenario {
        var scenario = self
        scenario.ownCohabitantId = cohabitantId
        return scenario
    }

    /// 本人が入っているグループのID（fixture）
    static var cohabitantId: String {
        guard let cohabitantId = account.cohabitantId else {
            preconditionFailure("シナリオの本人はグループに入っている")
        }
        return cohabitantId
    }

}

extension Scenario {

    /// `ownCohabitantId`のグループに入っている本人
    var ownAccount: Account {
        Account(id: Self.account.id, userName: Self.account.userName, cohabitantId: ownCohabitantId)
    }

}

/// ドキュメントのパス
///
/// - Note: アプリが読み書きするパス（`HometeFirebaseClients`の`CollectionPath`・`FirestoreExtensionForReferencePath`）と合わせる。
///         そちらはFirebase SDKに依存していて、Linuxでビルドするこのモジュールからは使えないため、ここに書く。
///         ずれるとエミュレーターで動かしたときに家事が出ないので、行動テストで気づける
private enum SeedPath {

    static func account(_ id: String) -> String {
        "Account/\(id)"
    }

    static func cohabitant(_ id: String) -> String {
        "Cohabitant/\(id)"
    }

    static func housework(cohabitantId: String, id: String) -> String {
        "\(cohabitant(cohabitantId))/Houseworks/\(id)"
    }

    /// 家事のドキュメントのパス（`Cohabitant/{cohabitantId}/Houseworks/{id}`）か
    static func isHousework(_ path: String) -> Bool {
        let components = path.split(separator: "/")
        return components.count == 4 && components[0] == "Cohabitant" && components[2] == "Houseworks"
    }

}
