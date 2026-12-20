//
//  EmulatorTestGroup.swift
//  InfraPackage
//

import FirebaseFirestore
import HometeDomain
import HometeEmulatorClients
import HometeEmulatorSupport

/// テストごとにエミュレーターへ入れる、同居人グループと3人のユーザー
///
/// uid・グループのIDに、テストが渡す名前空間を付ける。ほかのテスト・前に流した分・ほかのプロセスとぶつからないので、
/// エミュレーターの中身を消さずに何度でも流せる（固定のuidを並べて作ると`DUPLICATE_LOCAL_ID`で落ちる）。
@MainActor
struct EmulatorTestGroup {

    let cohabitantId: String
    /// 自分（グループのメンバー）
    let own: Account
    /// 同居人（グループのメンバー）
    let partner: Account
    /// グループに入っていないユーザー。ルールで拒否されることを確かめる
    let outsider: Account
    let firebase: EmulatorFirebase
    let firestoreEmulator: FirestoreEmulator

    /// エミュレーターにユーザーとAccount・Cohabitantを入れる
    /// - Parameter namespace: テストごとに変わる値（`UUID().uuidString`など）
    static func seed(namespace: String) async throws -> Self {
        let environment = EmulatorEnvironment.current
        let firebase = EmulatorFirebase.configure(environment: environment)
        let cohabitantId = "\(namespace)-cohabitant"
        let own = Account(id: "\(namespace)-own", userName: "自分", cohabitantId: cohabitantId)
        let partner = Account(id: "\(namespace)-partner", userName: "同居人", cohabitantId: cohabitantId)
        let outsider = Account(id: "\(namespace)-outsider", userName: "よその人", cohabitantId: nil)
        let group = Self(
            cohabitantId: cohabitantId,
            own: own,
            partner: partner,
            outsider: outsider,
            firebase: firebase,
            firestoreEmulator: FirestoreEmulator(environment: environment)
        )

        let auth = AuthEmulator(environment: environment)
        for account in [own, partner, outsider] {
            try await auth.createUser(.init(uid: account.id, displayName: account.userName))
        }
        let firestore = Firestore.firestore()
        let accounts = try [own, partner, outsider].map { account in
            try EmulatorDocument(path: firestore.accountRef(id: account.id).path, encoding: account)
        }
        let cohabitant = try EmulatorDocument(
            path: firestore.cohabitantRef(id: cohabitantId).path,
            encoding: CohabitantData(id: cohabitantId, members: [own.id, partner.id])
        )
        try await group.firestoreEmulator.write(accounts + [cohabitant])
        return group
    }

    /// そのユーザーとしてサインインする
    func signIn(as account: Account) async throws {
        try await firebase.signIn(uid: account.id)
    }

    /// グループの家事のドキュメントのパス（アプリと同じ`houseworkListRef`から作る）
    func houseworkPath(_ houseworkId: String) -> String {
        Firestore.firestore().houseworkListRef(id: cohabitantId).document(houseworkId).path
    }

    /// エミュレーターへ直接書く（ルールを通さない）、グループの家事のドキュメント
    func houseworkDocument(_ item: HouseworkItem) throws -> EmulatorDocument {
        try EmulatorDocument(path: houseworkPath(item.id), encoding: item)
    }

}
