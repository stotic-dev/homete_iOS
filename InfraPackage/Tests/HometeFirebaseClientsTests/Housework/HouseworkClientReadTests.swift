//
//  HouseworkClientReadTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `HouseworkClient`の読み取りと購読
    @MainActor
    struct HouseworkClientReadTests {

        private let client = HouseworkClient.liveValue

        @Test("期間を指定して読むと、その期間の日付の家事だけが返る")
        func fetchItemsReturnsItemsInPeriod() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.firestoreEmulator.write([
                group.houseworkDocument(.makeForTest(id: "before", indexedDate: EmulatorFixture.day(-2))),
                group.houseworkDocument(.makeForTest(id: "first", indexedDate: EmulatorFixture.day(-1))),
                group.houseworkDocument(.makeForTest(id: "last", indexedDate: EmulatorFixture.day(1))),
                group.houseworkDocument(.makeForTest(id: "after", indexedDate: EmulatorFixture.day(2))),
            ])
            try await group.signIn(as: group.own)

            // Act

            let actual = try await client.fetchItems(
                group.cohabitantId,
                EmulatorFixture.day(-1),
                EmulatorFixture.day(1)
            )

            // Assert

            let expected: [HouseworkItem] = [
                .makeForTest(id: "first", indexedDate: EmulatorFixture.day(-1)),
                .makeForTest(id: "last", indexedDate: EmulatorFixture.day(1)),
            ]
            #expect(actual.sorted { $0.id < $1.id } == expected)
        }

        @Test("購読すると、同居人が足した家事のうち、基準日の前後の日付のものだけが届く")
        func snapshotListenerDeliversItemsAroundAnchorDate() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let listenerId = UUID().uuidString
            try await group.signIn(as: group.own)
            let stream = await client.snapshotListener(listenerId, group.cohabitantId, EmulatorFixture.now, 1)
            let recorder = StreamRecorder(stream) {
                await client.removeListener(listenerId)
            }
            defer { recorder.cancel() }
            await waitUntil { recorder.last != nil }

            // Act

            // 同居人の端末からの書き込みに見立てて、エミュレーターへ直接書く
            try await group.firestoreEmulator.write([
                group.houseworkDocument(.makeForTest(id: "yesterday", indexedDate: EmulatorFixture.day(-1))),
                group.houseworkDocument(.makeForTest(id: "far", indexedDate: EmulatorFixture.day(2))),
                group.houseworkDocument(.makeForTest(id: "tomorrow", indexedDate: EmulatorFixture.day(1))),
            ])

            // Assert

            let expected: [HouseworkItem] = [
                .makeForTest(id: "tomorrow", indexedDate: EmulatorFixture.day(1)),
                .makeForTest(id: "yesterday", indexedDate: EmulatorFixture.day(-1)),
            ]
            await waitUntil { recorder.last?.sorted { $0.id < $1.id } == expected }
            #expect(recorder.last?.sorted { $0.id < $1.id } == expected)
        }

    }

}
