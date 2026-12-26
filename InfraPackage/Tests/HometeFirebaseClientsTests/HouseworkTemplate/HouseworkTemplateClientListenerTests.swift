//
//  HouseworkTemplateClientListenerTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `HouseworkTemplateClient`の5種類の購読
    ///
    /// どれも、同居人の端末からの書き込みに見立ててエミュレーターへ直接書き、その内容が届くことを確かめる
    @MainActor
    struct HouseworkTemplateClientListenerTests {

        private let client = HouseworkTemplateClient.liveValue

        @Test("テンプレートの一覧を購読すると、同居人が作ったテンプレートが届く")
        func templatesListenerDeliversNewTemplate() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let listenerId = UUID().uuidString
            try await group.signIn(as: group.own)
            let recorder = await StreamRecorder(client.addTemplatesSnapshotListener(listenerId, group.cohabitantId)) {
                await client.removeListener(listenerId)
            }
            defer { recorder.cancel() }
            await waitUntil { recorder.last != nil }

            // Act

            try await group.firestoreEmulator.write([group.templateDocument("weekly", name: "毎週", version: 0)])

            // Assert

            let expected = [HouseworkTemplateMeta(templateId: "weekly", name: "毎週")]
            await waitUntil { recorder.last == expected }
            #expect(recorder.last == expected)
        }

        @Test("曜日ごとの家事を購読すると、同居人が書き換えた曜日の家事が届く")
        func daysListenerDeliversUpdatedDay() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let listenerId = UUID().uuidString
            let templateId = TemplateFixture.templateId
            try await group.signIn(as: group.own)
            let stream = await client.addDaysSnapshotListener(listenerId, templateId, group.cohabitantId)
            let recorder = StreamRecorder(stream) {
                await client.removeListener(listenerId)
            }
            defer { recorder.cancel() }
            await waitUntil { recorder.last != nil }
            let monday = HouseworkTemplateDay(dayOfWeek: .monday, items: [TemplateFixture.item("dishes")])

            // Act

            try await group.firestoreEmulator.write([group.templateDayDocument(templateId, monday)])

            // Assert

            await waitUntil { recorder.last == [monday] }
            #expect(recorder.last == [monday])
        }

        @Test("毎月の家事を購読すると、同居人が足した毎月の家事が届く")
        func monthlyItemsListenerDeliversNewItem() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let listenerId = UUID().uuidString
            let templateId = TemplateFixture.templateId
            try await group.signIn(as: group.own)
            let stream = await client.addMonthlyItemsSnapshotListener(listenerId, templateId, group.cohabitantId)
            let recorder = StreamRecorder(stream) {
                await client.removeListener(listenerId)
            }
            defer { recorder.cancel() }
            await waitUntil { recorder.last != nil }
            let rent = TemplateFixture.monthlyItem("rent", day: 27)

            // Act

            try await group.firestoreEmulator.write([group.templateMonthlyItemDocument(templateId, rent)])

            // Assert

            await waitUntil { recorder.last == [rent] }
            #expect(recorder.last == [rent])
        }

        @Test("編集者を購読すると、同居人が編集を始めたことが届く")
        func editorsListenerDeliversPartnerEditor() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let listenerId = UUID().uuidString
            let templateId = TemplateFixture.templateId
            try await group.signIn(as: group.own)
            let stream = await client.addEditorsSnapshotListener(listenerId, templateId, group.cohabitantId)
            let recorder = StreamRecorder(stream) {
                await client.removeListener(listenerId)
            }
            defer { recorder.cancel() }
            await waitUntil { recorder.last != nil }
            let partnerEditor = TemplateFixture.editor(group.partner.id)

            // Act

            try await group.firestoreEmulator.write([group.templateEditorDocument(templateId, partnerEditor)])

            // Assert

            await waitUntil { recorder.last == [partnerEditor] }
            #expect(recorder.last == [partnerEditor])
        }

        @Test("テンプレートの版を購読すると、同居人の保存で上がった版が届く")
        func metaVersionListenerDeliversIncrementedVersion() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let listenerId = UUID().uuidString
            let templateId = TemplateFixture.templateId
            try await group.firestoreEmulator.write([group.templateDocument(templateId, name: "毎週", version: 1)])
            try await group.signIn(as: group.own)
            let stream = await client.addMetaVersionSnapshotListener(listenerId, templateId, group.cohabitantId)
            let recorder = StreamRecorder(stream) {
                await client.removeListener(listenerId)
            }
            defer { recorder.cancel() }
            await waitUntil { recorder.last == 1 }

            // Act

            try await group.firestoreEmulator.write([group.templateDocument(templateId, name: "毎週", version: 2)])

            // Assert

            await waitUntil { recorder.last == 2 }
            #expect(recorder.last == 2)
        }

    }

}
