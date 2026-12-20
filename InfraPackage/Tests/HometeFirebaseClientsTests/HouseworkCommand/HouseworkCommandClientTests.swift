//
//  HouseworkCommandClientTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `HouseworkCommandClient`の完了以外の操作（ありがとう・もう一度やった・手伝った人・未完了に戻す・やらない）
    @MainActor
    struct HouseworkCommandClientTests {

        private let client = HouseworkCommandClient.liveValue

        @Test("同居人が完了にした家事にコメント付きでありがとうを送ると、記録され、家事にコメントが残る")
        func sendThanksRecordsComment() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let item = completed(by: group.partner.id)
            try await group.firestoreEmulator.write([group.houseworkDocument(item)])
            try await group.signIn(as: group.own)
            let calledAt = Date.now

            // Act

            let actual = try await client.sendThanks(["laundry"], "ありがとう", group.cohabitantId)

            // Assert

            #expect(actual == [.recorded])
            let stored = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let sentAt = try requireServerTime(stored.first?.thanks[group.own.id]?.sentAt, calledAt: calledAt)
            let expected = completed(
                by: group.partner.id,
                thanks: [group.own.id: .init(comment: "ありがとう", sentAt: sentAt)]
            )
            #expect(stored == [expected])
        }

        @Test("自分だけが担当者の家事にありがとうを送ると、何もしない")
        func sendThanksToOwnHouseworkIsSkipped() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let item = completed(by: group.own.id)
            try await group.firestoreEmulator.write([group.houseworkDocument(item)])
            try await group.signIn(as: group.own)

            // Act

            let actual = try await client.sendThanks(["laundry"], nil, group.cohabitantId)

            // Assert

            #expect(actual == [.skipped])
            #expect(try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId) == [item])
        }

        @Test("完了した家事をもう一度やったことにすると、元の家事は残り、自分が満額の担当者の家事が新しく作られる")
        func redoCreatesCompletedHousework() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let item = completed(by: group.partner.id)
            try await group.firestoreEmulator.write([group.houseworkDocument(item)])
            try await group.signIn(as: group.own)
            let calledAt = Date.now

            // Act

            try await client.redo("laundry", group.cohabitantId)

            // Assert

            let stored = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let redone = try #require(stored.first { $0.id != "laundry" })
            let expectedRedone = try HouseworkItem.makeForTest(
                id: redone.id,
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                point: 10,
                state: .completed,
                executors: [.init(userId: group.own.id, percentage: 100, point: 10)],
                executedAt: requireServerTime(redone.executedAt, calledAt: calledAt),
                createdAt: requireServerTime(redone.createdAt, calledAt: calledAt)
            )
            #expect(Set(stored.map(\.id)) == ["laundry", redone.id])
            #expect(stored.first { $0.id == "laundry" } == item)
            #expect(redone == expectedRedone)
        }

        @Test("手伝った人を足すと、合計のポイントを変えずに担当者を入れ替え、書いた担当者を返す")
        func addHelpersReplacesExecutors() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.firestoreEmulator.write([group.houseworkDocument(completed(by: group.own.id))])
            try await group.signIn(as: group.own)
            let shares = [
                HouseworkExecutorShare(userId: group.own.id, percentage: 60),
                HouseworkExecutorShare(userId: group.partner.id, percentage: 40),
            ]

            // Act

            let actual = try await client.addHelpers("laundry", shares, group.cohabitantId)

            // Assert

            let executors = [
                HouseworkExecutor(userId: group.own.id, percentage: 60, point: 6),
                HouseworkExecutor(userId: group.partner.id, percentage: 40, point: 4),
            ]
            #expect(actual == executors)
            let stored = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            #expect(stored == [completed(executors: executors)])
        }

        @Test("未完了に戻すと、担当者・完了日時・ありがとうが消える")
        func returnToIncompleteClearsCompletion() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let item = completed(
                by: group.partner.id,
                thanks: [group.own.id: .init(comment: nil, sentAt: EmulatorFixture.now)]
            )
            try await group.firestoreEmulator.write([group.houseworkDocument(item)])
            try await group.signIn(as: group.own)

            // Act

            try await client.returnToIncomplete(["laundry"], group.cohabitantId)

            // Assert

            let expected = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                point: 10,
                createdAt: EmulatorFixture.now
            )
            #expect(try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId) == [expected])
        }

        @Test("まだ登録されていない家事を「やらない」にすると、その内容で「やらない」の家事が作られる")
        func skipUnregisteredHouseworkCreatesNotTodo() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let item = HouseworkItem.makeForTest(
                id: "dishes",
                indexedDate: EmulatorFixture.today,
                title: "皿洗い",
                point: 10
            )
            let calledAt = Date.now

            // Act

            try await client.skip([.init(item: item, isRegistered: false)], group.cohabitantId)

            // Assert

            let stored = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = try HouseworkItem.makeForTest(
                id: "dishes",
                indexedDate: EmulatorFixture.today,
                title: "皿洗い",
                point: 10,
                state: .notTodo,
                createdAt: requireServerTime(stored.first?.createdAt, calledAt: calledAt)
            )
            #expect(stored == [expected])
        }

    }

}

private extension FirebaseClientsEmulatorTests.HouseworkCommandClientTests {

    /// 完了済みの洗濯（10ポイント）
    func completed(
        by userId: String,
        thanks: [String: HouseworkThanks] = [:]
    ) -> HouseworkItem {
        completed(executors: [.init(userId: userId, percentage: 100, point: 10)], thanks: thanks)
    }

    func completed(
        executors: [HouseworkExecutor],
        thanks: [String: HouseworkThanks] = [:]
    ) -> HouseworkItem {
        .makeForTest(
            id: "laundry",
            indexedDate: EmulatorFixture.today,
            title: "洗濯",
            point: 10,
            state: .completed,
            executors: executors,
            executedAt: EmulatorFixture.now,
            thanks: thanks,
            createdAt: EmulatorFixture.now
        )
    }

}
