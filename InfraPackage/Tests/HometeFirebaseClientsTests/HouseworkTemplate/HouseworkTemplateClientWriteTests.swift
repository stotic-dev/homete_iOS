//
//  HouseworkTemplateClientWriteTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `HouseworkTemplateClient`のテンプレートの作成・更新・追記
    ///
    /// 結果は、アプリに出さない`version`まで見るため、エミュレーターのREST APIで読む
    @MainActor
    struct HouseworkTemplateClientWriteTests {

        private let client = HouseworkTemplateClient.liveValue

        @Test("テンプレートを作ると、版0のメタ情報が保存される")
        func upsertTemplateStoresMetaWithVersionZero() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)

            // Act

            let meta = HouseworkTemplateMeta(templateId: TemplateFixture.templateId, name: "毎週")
            try await client.upsertTemplate(meta, group.cohabitantId)

            // Assert

            let actual = try await group.firestoreEmulator.document(at: group.templatePath(TemplateFixture.templateId))
            let expected = try group.templateDocument(TemplateFixture.templateId, name: "毎週", version: 0)
            #expect(actual == expected)
        }

        @Test("手元の版がサーバーと同じなら、曜日・毎月の家事をまとめて書き換え、版を1つ上げる")
        func updateTemplateWritesChangesAndIncrementsVersion() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let templateId = TemplateFixture.templateId
            let removed = TemplateFixture.monthlyItem("rent", day: 1)
            let added = TemplateFixture.monthlyItem("water", day: 25)
            let monday = HouseworkTemplateDay(dayOfWeek: .monday, items: [TemplateFixture.item("dishes")])
            try await group.firestoreEmulator.write([
                group.templateDocument(templateId, name: "毎週", version: 2),
                group.templateMonthlyItemDocument(templateId, removed),
            ])
            try await group.signIn(as: group.own)
            let update = HouseworkTemplateUpdate(
                days: [monday],
                upsertedMonthlyItems: [added],
                deletedMonthlyItemIds: [removed.id]
            )

            // Act

            try await client.updateTemplate(update, templateId, group.cohabitantId, 2)

            // Assert

            let actual = try await storedDocuments(group: group, paths: [
                group.templatePath(templateId),
                group.templateDayPath(templateId, .monday),
                group.templateMonthlyItemPath(templateId, removed.id.id),
                group.templateMonthlyItemPath(templateId, added.id.id),
            ])
            let expected = try [
                group.templateDocument(templateId, name: "毎週", version: 3),
                group.templateDayDocument(templateId, monday),
                nil,
                group.templateMonthlyItemDocument(templateId, added),
            ]
            #expect(actual == expected)
        }

        @Test("手元の版がサーバーより古いと、競合で失敗し、何も書き換えない")
        func updateTemplateWithStaleVersionConflicts() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let templateId = TemplateFixture.templateId
            try await group.firestoreEmulator.write([group.templateDocument(templateId, name: "毎週", version: 3)])
            try await group.signIn(as: group.own)
            let update = HouseworkTemplateUpdate(
                days: [HouseworkTemplateDay(dayOfWeek: .monday, items: [TemplateFixture.item("dishes")])]
            )

            // Act

            // 同居人が先に保存して、版が2から3に上がっていた
            await #expect(throws: HouseworkTemplateError.versionConflict) {
                try await client.updateTemplate(update, templateId, group.cohabitantId, 2)
            }

            // Assert

            let actual = try await storedDocuments(group: group, paths: [
                group.templatePath(templateId),
                group.templateDayPath(templateId, .monday),
            ])
            #expect(try actual == [group.templateDocument(templateId, name: "毎週", version: 3), nil])
        }

        @Test("毎週の家事を足すと、指定した曜日のそれぞれで、今ある家事の後ろに追記し、版を1つ上げる")
        func appendWeeklyItemAppendsToEachDay() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let templateId = TemplateFixture.templateId
            let existing = TemplateFixture.item("dishes")
            let appended = TemplateFixture.item("trash")
            try await group.firestoreEmulator.write([
                group.templateDocument(templateId, name: "毎週", version: 1),
                group.templateDayDocument(templateId, .init(dayOfWeek: .monday, items: [existing])),
            ])
            try await group.signIn(as: group.own)

            // Act

            try await client.appendItem(appended, .weekly([.monday, .thursday]), templateId, group.cohabitantId)

            // Assert

            let actual = try await storedDocuments(group: group, paths: [
                group.templatePath(templateId),
                group.templateDayPath(templateId, .monday),
                group.templateDayPath(templateId, .thursday),
            ])
            let expected = try [
                group.templateDocument(templateId, name: "毎週", version: 2),
                group.templateDayDocument(templateId, .init(dayOfWeek: .monday, items: [existing, appended])),
                group.templateDayDocument(templateId, .init(dayOfWeek: .thursday, items: [appended])),
            ]
            #expect(actual == expected)
        }

        @Test("毎月の家事を足すと、毎月の家事として保存し、版を1つ上げる")
        func appendMonthlyItemStoresMonthlyItem() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let templateId = TemplateFixture.templateId
            try await group.firestoreEmulator.write([group.templateDocument(templateId, name: "毎月", version: 1)])
            try await group.signIn(as: group.own)

            // Act

            try await client.appendItem(
                TemplateFixture.item("rent"),
                .monthly(.dayOfMonth(27)),
                templateId,
                group.cohabitantId
            )

            // Assert

            let actual = try await storedDocuments(group: group, paths: [
                group.templatePath(templateId),
                group.templateMonthlyItemPath(templateId, "rent"),
            ])
            let expected = try [
                group.templateDocument(templateId, name: "毎月", version: 2),
                group.templateMonthlyItemDocument(templateId, TemplateFixture.monthlyItem("rent", day: 27)),
            ]
            #expect(actual == expected)
        }

        private func storedDocuments(group: EmulatorTestGroup, paths: [String]) async throws -> [EmulatorDocument?] {
            var documents: [EmulatorDocument?] = []
            for path in paths {
                try await documents.append(group.firestoreEmulator.document(at: path))
            }
            return documents
        }

    }

}
