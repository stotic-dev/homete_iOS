//
//  ScenarioSeedTests.swift
//  AgentToolsPackage
//

import Foundation
import HometeEmulatorSupport
import HometeScenarioSupport
import Testing

/// シナリオの定義から作る、エミュレーターのシード
struct ScenarioSeedTests {

    @Test("メンバーのユーザー・アカウント・グループと、サーバーに保存されている家事（画面より新しい状態）を入れる")
    func seedFromScenario() throws {
        // Act

        let actual = try Scenario.completedByPartner.makeSeed()

        // Assert

        #expect(actual == ExpectedSeed.completedByPartner)
    }

    @Test("別のグループに入れたシナリオでは、アカウント・グループ・家事をそのグループのIDで入れる")
    func seedInOtherCohabitant() throws {
        // Act

        let actual = try Scenario.completedByPartner.inCohabitant("other-cohabitant").makeSeed()

        // Assert

        #expect(actual == ExpectedSeed.completedByPartner(cohabitantId: "other-cohabitant"))
    }

}

/// 起動しているエミュレーターにシードを入れる
///
/// `FIRESTORE_EMULATOR_HOST`が設定されているとき（`firebase emulators:exec`の中など）だけ流す。CIでは流さない（ADR-0081）
@Suite(.enabled(if: ProcessInfo.processInfo.environment["FIRESTORE_EMULATOR_HOST"] != nil), .serialized)
struct ScenarioSeedEmulatorTests {

    private let environment = EmulatorEnvironment.current

    @Test("シードを入れると、書いたものにFunctionsが保持期限を付けた形で読め、別のシナリオのシードを入れると前のシナリオの家事は消える")
    func applySeedReplacesPreviousScenario() async throws {
        // Arrange

        let firestore = FirestoreEmulator(environment: environment)
        let seed = try Scenario.completedByPartner.makeSeed()
        try await seed.apply(to: environment)
        var written: [EmulatorDocument?] = []
        for document in ExpectedSeed.completedByPartner.documents {
            try await written.append(firestore.document(at: document.path))
        }

        // Act

        try await Scenario.empty.makeSeed().apply(to: environment)

        // Assert

        #expect(written == ExpectedSeed.completedByPartnerWithExpiredAt)
        let laundryAfterEmpty = try await firestore.document(at: "Cohabitant/fixture-cohabitant/Houseworks/laundry")
        #expect(laundryAfterEmpty == nil)
        try await firestore.clear()
        try await AuthEmulator(environment: environment).clear()
    }

}

/// `completed-by-partner`のシードの期待値
///
/// シードの変換（`FirestoreValueEncoder`）を通さず、アプリの`Firestore.Encoder`が書く形をFirestoreの値で直接書く
private enum ExpectedSeed {

    /// シナリオの現在日時（2026/1/1 12:00 JST）の0時
    static let today = Date(timeIntervalSince1970: 1_767_193_200)

    static let completedByPartner = completedByPartner(cohabitantId: "fixture-cohabitant")

    /// シナリオの家事の日付（2026/1/1）から1年後。無料プランのグループで、家事の日付が登録日時より前なので、
    /// Functions（`sethouseworkexpiredat`）は家事の日付を起点にする
    static let expiredAt = Date(timeIntervalSince1970: 1_798_729_200)

    /// `completed-by-partner`のシードを入れ、Functionsが家事に保持期限を付けた後のドキュメント
    static let completedByPartnerWithExpiredAt: [EmulatorDocument] = completedByPartner.documents.map { document in
        guard document.path.contains("/Houseworks/") else { return document }
        var fields = document.fields
        fields["expiredAt"] = .timestamp(expiredAt)
        return EmulatorDocument(path: document.path, fields: fields)
    }

    /// `cohabitantId`のグループに入れた`completed-by-partner`のシード
    static func completedByPartner(cohabitantId: String) -> ScenarioSeed {
        ScenarioSeed(
            users: [.init(uid: "own", displayName: "たいち"), .init(uid: "partner", displayName: "はなこ")],
            documents: [
                .init(path: "Account/own", fields: [
                    "id": .string("own"),
                    "userName": .string("たいち"),
                    "cohabitantId": .string(cohabitantId),
                    "isPremium": .boolean(false),
                ]),
                .init(path: "Account/partner", fields: [
                    "id": .string("partner"),
                    "userName": .string("はなこ"),
                    "cohabitantId": .string(cohabitantId),
                    "isPremium": .boolean(false),
                    "profileImageStoragePath": .string("Account/partner/ProfileImages/partner.jpg"),
                ]),
                .init(path: "Cohabitant/\(cohabitantId)", fields: [
                    "id": .string(cohabitantId),
                    "members": .array([.string("own"), .string("partner")]),
                ]),
                .init(path: "Cohabitant/\(cohabitantId)/Houseworks/laundry", fields: housework(
                    id: "laundry",
                    title: "洗濯",
                    point: 10,
                    createdOrder: 0,
                    completedBy: "partner"
                )),
                .init(path: "Cohabitant/\(cohabitantId)/Houseworks/cleaning", fields: housework(
                    id: "cleaning",
                    title: "掃除",
                    point: 20,
                    createdOrder: 1,
                    completedBy: nil
                )),
                .init(path: "Cohabitant/\(cohabitantId)/Houseworks/cooking", fields: housework(
                    id: "cooking",
                    title: "料理",
                    point: 30,
                    createdOrder: 2,
                    completedBy: "partner"
                )),
            ]
        )
    }

    /// 家事のドキュメントのフィールド。完了済みなら、担当者1人が満額を受け取り、今日の0時に完了した形
    static func housework(
        id: String,
        title: String,
        point: Int64,
        createdOrder: Int,
        completedBy executorId: String?
    ) -> [String: FirestoreValue] {
        var fields: [String: FirestoreValue] = [
            "id": .string(id),
            "indexedDate": .map(["value": .timestamp(today)]),
            "title": .string(title),
            "point": .integer(point),
            "effort": .string("normal"),
            "thanks": .map([:]),
            "createdAt": .timestamp(today.addingTimeInterval(TimeInterval(createdOrder))),
        ]
        if let executorId {
            fields["state"] = .map(["completed": .map([:])])
            fields["executors"] = .array([.map([
                "userId": .string(executorId),
                "percentage": .integer(100),
                "point": .integer(point),
            ])])
            fields["executorId"] = .string(executorId)
            fields["executedAt"] = .timestamp(today)
        } else {
            fields["state"] = .map(["incomplete": .map([:])])
            fields["executors"] = .array([])
        }
        return fields
    }

}
