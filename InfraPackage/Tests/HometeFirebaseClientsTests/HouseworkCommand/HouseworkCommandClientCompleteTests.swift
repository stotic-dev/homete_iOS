//
//  HouseworkCommandClientCompleteTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `HouseworkCommandClient`の完了（`completehouseworks`）と、Functionsのエラーの変換
    @MainActor
    struct HouseworkCommandClientCompleteTests {

        private let client = HouseworkCommandClient.liveValue

        @Test("登録済みの家事を完了にすると、呼び出した人が頑張り度で上乗せしたポイントの担当者になる")
        func completeRegisteredHousework() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let item = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                point: 10,
                createdAt: EmulatorFixture.now
            )
            try await group.firestoreEmulator.write([group.houseworkDocument(item)])
            try await group.signIn(as: group.own)
            let command = HouseworkCompletionCommand(item: item, isRegistered: true, executors: nil, effort: .hard)
            let calledAt = Date.now

            // Act

            let actual = try await client.complete([command], group.cohabitantId)

            // Assert

            let executors = [HouseworkExecutor(userId: group.own.id, percentage: 100, point: 12)]
            #expect(actual == [HouseworkCompletionResult(houseworkId: "laundry", executors: executors)])
            let stored = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = try HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                point: 10,
                state: .completed,
                executors: executors,
                effort: .hard,
                executedAt: requireServerTime(stored.first?.executedAt, calledAt: calledAt),
                createdAt: EmulatorFixture.now
            )
            #expect(stored == [expected])
        }

        @Test("まだ登録されていない家事を担当者の割合つきで完了にすると、その内容で完了済みの家事が作られる")
        func completeUnregisteredHouseworkWithExecutors() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)
            let item = HouseworkItem.makeForTest(
                id: "dishes",
                indexedDate: EmulatorFixture.today,
                title: "皿洗い",
                point: 10
            )
            let command = HouseworkCompletionCommand(
                item: item,
                isRegistered: false,
                executors: [
                    .init(userId: group.own.id, percentage: 50),
                    .init(userId: group.partner.id, percentage: 50),
                ],
                effort: .normal
            )
            let calledAt = Date.now

            // Act

            let actual = try await client.complete([command], group.cohabitantId)

            // Assert

            let executors = [
                HouseworkExecutor(userId: group.own.id, percentage: 50, point: 5),
                HouseworkExecutor(userId: group.partner.id, percentage: 50, point: 5),
            ]
            #expect(actual == [HouseworkCompletionResult(houseworkId: "dishes", executors: executors)])
            let stored = try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId)
            let expected = try HouseworkItem.makeForTest(
                id: "dishes",
                indexedDate: EmulatorFixture.today,
                title: "皿洗い",
                point: 10,
                state: .completed,
                executors: executors,
                executedAt: requireServerTime(stored.first?.executedAt, calledAt: calledAt),
                createdAt: requireServerTime(stored.first?.createdAt, calledAt: calledAt)
            )
            #expect(stored == [expected])
        }

        @Test("同居人が先に完了にしていた家事を未完了のつもりで完了にすると、同居人が変えたエラーになり、同居人の完了が残る")
        func completeHouseworkChangedByOther() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let incomplete = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                point: 10,
                createdAt: EmulatorFixture.now
            )
            let completedByPartner = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                point: 10,
                state: .completed,
                executors: [.init(userId: group.partner.id, percentage: 100, point: 10)],
                executedAt: EmulatorFixture.now,
                createdAt: EmulatorFixture.now
            )
            try await group.firestoreEmulator.write([group.houseworkDocument(completedByPartner)])
            try await group.signIn(as: group.own)
            let command = HouseworkCompletionCommand(
                item: incomplete,
                isRegistered: true,
                executors: nil,
                effort: .normal
            )

            // Act

            await #expect(throws: DomainError.houseworkChangedByOther) {
                try await client.complete([command], group.cohabitantId)
            }

            // Assert

            #expect(try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId) == [completedByPartner])
        }

        @Test("同じ日・同じテンプレートの家事が登録済みなのに、まだ無いつもりで完了にすると、登録済みのエラーになる")
        func completeTemplateHouseworkAlreadyRegistered() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let templateItemId = HouseworkTemplateItem.ItemId(id: "template-laundry")
            let registered = HouseworkItem.makeForTest(
                id: "laundry-by-partner",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                point: 10,
                templateHouseworkItemId: templateItemId,
                createdAt: EmulatorFixture.now
            )
            try await group.firestoreEmulator.write([group.houseworkDocument(registered)])
            try await group.signIn(as: group.own)
            let item = HouseworkItem.makeForTest(
                id: "laundry-on-own-screen",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                point: 10,
                templateHouseworkItemId: templateItemId
            )
            let command = HouseworkCompletionCommand(item: item, isRegistered: false, executors: nil, effort: .normal)

            // Act

            await #expect(throws: DomainError.houseworkAlreadyRegistered) {
                try await client.complete([command], group.cohabitantId)
            }

            // Assert

            #expect(try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId) == [registered])
        }

        @Test("グループに入っていないユーザーが完了にすると、関数に拒否され、エラーは変換せずに返る")
        func outsiderCannotComplete() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let item = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                point: 10
            )
            try await group.firestoreEmulator.write([group.houseworkDocument(item)])
            try await group.signIn(as: group.outsider)
            let command = HouseworkCompletionCommand(item: item, isRegistered: true, executors: nil, effort: .normal)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.complete([command], group.cohabitantId)
            }

            // Assert

            #expect(functionsErrorCode(of: error) == .permissionDenied)
            // グループの外の人には家事が読めないので、メンバーとして読み直す
            try await group.signIn(as: group.own)
            #expect(try await group.firebase.houseworkItems(cohabitantId: group.cohabitantId) == [item])
        }

        @Test("サインインしていないときに完了にすると、認証のエラーになる")
        func completeWithoutSignInFails() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try? AccountAuthClient.liveValue.signOut()
            let item = HouseworkItem.makeForTest(
                id: "laundry",
                indexedDate: EmulatorFixture.today,
                title: "洗濯",
                point: 10
            )
            let command = HouseworkCompletionCommand(item: item, isRegistered: false, executors: nil, effort: .normal)

            // Act & Assert

            await #expect(throws: DomainError.failAuth) {
                try await client.complete([command], group.cohabitantId)
            }
        }

    }

}
