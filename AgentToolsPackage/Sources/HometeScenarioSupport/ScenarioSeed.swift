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

    /// エミュレーターの中身を消してから、ユーザーとドキュメントを入れる
    public func apply(to environment: EmulatorEnvironment) async throws {
        let auth = AuthEmulator(environment: environment)
        let firestore = FirestoreEmulator(environment: environment)
        try await auth.clear()
        try await firestore.clear()
        for user in users {
            try await auth.createUser(user)
        }
        try await firestore.write(documents)
    }

}

public extension Scenario {

    /// エミュレーターに入れておくユーザーとドキュメント
    func makeSeed() throws -> ScenarioSeed {
        let today = Self.startOfToday
        let cohabitantId = ownCohabitantId
        let members = Self.members.value
        let accounts = members.map { member in
            Account(id: member.id, userName: member.userName, cohabitantId: cohabitantId)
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

}
