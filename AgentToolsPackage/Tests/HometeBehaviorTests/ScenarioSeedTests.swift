//
//  ScenarioSeedTests.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeScenarioSupport
import Testing

/// シナリオの定義から作る、エミュレーターのシード
struct ScenarioSeedTests {

    /// シナリオの現在日時（2026/1/1 12:00 JST）の0時
    private static let today = Date(timeIntervalSince1970: 1_767_193_200)

    @Test("メンバーのユーザー・アカウント・グループと、サーバーに保存されている家事（画面より新しい状態）を入れる")
    func seedFromScenario() throws {
        // Act

        let actual = try Scenario.completedByPartner.makeSeed()

        // Assert

        let expected = try ScenarioSeed(
            users: [.init(uid: "own", displayName: "たいち"), .init(uid: "partner", displayName: "はなこ")],
            documents: [
                EmulatorDocument(
                    path: "Account/own",
                    encoding: Account(id: "own", userName: "たいち", cohabitantId: "fixture-cohabitant")
                ),
                EmulatorDocument(
                    path: "Account/partner",
                    encoding: Account(id: "partner", userName: "はなこ", cohabitantId: "fixture-cohabitant")
                ),
                EmulatorDocument(
                    path: "Cohabitant/fixture-cohabitant",
                    encoding: CohabitantData(id: "fixture-cohabitant", members: ["own", "partner"])
                ),
                EmulatorDocument(
                    path: "Cohabitant/fixture-cohabitant/Houseworks/laundry",
                    encoding: Self.item(
                        id: "laundry",
                        title: "洗濯",
                        point: 10,
                        createdOrder: 0,
                        state: .completed,
                        executors: [.init(userId: "partner", percentage: 100, point: 10)]
                    )
                ),
                EmulatorDocument(
                    path: "Cohabitant/fixture-cohabitant/Houseworks/cleaning",
                    encoding: Self.item(id: "cleaning", title: "掃除", point: 20, createdOrder: 1)
                ),
                EmulatorDocument(
                    path: "Cohabitant/fixture-cohabitant/Houseworks/cooking",
                    encoding: Self.item(
                        id: "cooking",
                        title: "料理",
                        point: 30,
                        createdOrder: 2,
                        state: .completed,
                        executors: [.init(userId: "partner", percentage: 100, point: 30)]
                    )
                ),
            ]
        )
        #expect(actual == expected)
    }

}

/// 起動しているエミュレーターにシードを入れる
///
/// `FIRESTORE_EMULATOR_HOST`が設定されているとき（`firebase emulators:exec`の中など）だけ流す。CIでは流さない（ADR-0081）
@Suite(.enabled(if: ProcessInfo.processInfo.environment["FIRESTORE_EMULATOR_HOST"] != nil), .serialized)
struct ScenarioSeedEmulatorTests {

    private let environment = EmulatorEnvironment.current

    @Test("シードを入れると書いたとおりに読め、別のシナリオのシードを入れると前のシナリオの家事は消える")
    func applySeedReplacesPreviousScenario() async throws {
        // Arrange

        let firestore = FirestoreEmulator(environment: environment)
        let seed = try Scenario.completedByPartner.makeSeed()
        try await seed.apply(to: environment)
        var written: [String: [String: FirestoreValue]] = [:]
        for document in seed.documents {
            written[document.path] = try await firestore.fields(at: document.path)
        }

        // Act

        try await Scenario.empty.makeSeed().apply(to: environment)

        // Assert

        let expected = Dictionary(uniqueKeysWithValues: seed.documents.map { ($0.path, $0.fields) })
        #expect(written == expected)
        let laundryAfterEmpty = try await firestore.fields(at: "Cohabitant/fixture-cohabitant/Houseworks/laundry")
        #expect(laundryAfterEmpty == nil)
        try await firestore.clear()
        try await AuthEmulator(environment: environment).clear()
    }

}

private extension ScenarioSeedTests {

    static func item(
        id: String,
        title: String,
        point: Int,
        createdOrder: Int,
        state: HouseworkState = .incomplete,
        executors: [HouseworkExecutor] = []
    ) -> HouseworkItem {
        HouseworkItem(
            id: id,
            indexedDate: .init(value: today),
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: .normal,
            executedAt: state == .completed ? today : nil,
            templateHouseworkItemId: nil,
            createdAt: today.addingTimeInterval(TimeInterval(createdOrder))
        )
    }

}
