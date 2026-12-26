//
//  HouseworkTemplateClientReadTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `HouseworkTemplateClient`の読み取り
    @MainActor
    struct HouseworkTemplateClientReadTests {

        private let client = HouseworkTemplateClient.liveValue

        @Test("グループのテンプレートを読むと、名前とIDの一覧が返る")
        func fetchTemplatesReturnsAllTemplates() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.firestoreEmulator.write([
                group.templateDocument("monthly", name: "毎月", version: 3),
                group.templateDocument("weekly", name: "毎週", version: 1),
            ])
            try await group.signIn(as: group.own)

            // Act

            let actual = try await client.fetchTemplates(group.cohabitantId)

            // Assert

            let expected = [
                HouseworkTemplateMeta(templateId: "monthly", name: "毎月"),
                HouseworkTemplateMeta(templateId: "weekly", name: "毎週"),
            ]
            #expect(actual == expected)
        }

        @Test("曜日ごとの家事を読むと、保存されている曜日の分だけが返る")
        func fetchDaysReturnsStoredDays() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let monday = HouseworkTemplateDay(dayOfWeek: .monday, items: [TemplateFixture.item("dishes")])
            let friday = HouseworkTemplateDay(
                dayOfWeek: .friday,
                items: [TemplateFixture.item("laundry"), TemplateFixture.item("trash")]
            )
            try await group.firestoreEmulator.write([
                group.templateDocument(TemplateFixture.templateId, name: "毎週", version: 1),
                group.templateDayDocument(TemplateFixture.templateId, monday),
                group.templateDayDocument(TemplateFixture.templateId, friday),
            ])
            try await group.signIn(as: group.own)

            // Act

            let actual = try await client.fetchDays(group.cohabitantId, TemplateFixture.templateId)

            // Assert

            #expect(actual == [monday, friday])
        }

        @Test("毎月の家事を読むと、このアプリが読めない種類のルールの家事だけを飛ばして返す")
        func fetchMonthlyItemsSkipsUnknownRule() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let first = TemplateFixture.monthlyItem("rent", day: 1)
            let last = TemplateFixture.monthlyItem("water", day: 25)
            // 新しいバージョンのアプリが、まだ無い種類のルールで書いたのに見立てる
            let unknown = EmulatorDocument(
                path: group.templateMonthlyItemPath(TemplateFixture.templateId, "future"),
                fields: [
                    "id": .string("future"),
                    "title": .string("future"),
                    "point": .integer(10),
                    "updatedAt": .timestamp(EmulatorFixture.now),
                    "rule": .map(["type": .string("lastWeekdayOfMonth")]),
                ]
            )
            try await group.firestoreEmulator.write([
                group.templateDocument(TemplateFixture.templateId, name: "毎月", version: 1),
                group.templateMonthlyItemDocument(TemplateFixture.templateId, first),
                unknown,
                group.templateMonthlyItemDocument(TemplateFixture.templateId, last),
            ])
            try await group.signIn(as: group.own)

            // Act

            let actual = try await client.fetchMonthlyItems(group.cohabitantId, TemplateFixture.templateId)

            // Assert

            #expect(actual == [first, last])
        }

        @Test("グループに入っていないユーザーがテンプレートを読むと拒否される")
        func outsiderCannotFetchTemplates() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.firestoreEmulator.write([
                group.templateDocument(TemplateFixture.templateId, name: "毎週", version: 1),
            ])
            try await group.signIn(as: group.outsider)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.fetchTemplates(group.cohabitantId)
            }

            // Assert

            #expect(firestoreErrorCode(of: error) == .permissionDenied)
        }

    }

}
