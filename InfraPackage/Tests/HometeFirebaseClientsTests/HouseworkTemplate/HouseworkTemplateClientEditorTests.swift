//
//  HouseworkTemplateClientEditorTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `HouseworkTemplateClient`の編集者（テンプレートを編集中のメンバー）の書き込み
    ///
    /// ルールでは、編集者のドキュメントは本人の分しか書けない
    @MainActor
    struct HouseworkTemplateClientEditorTests {

        private let client = HouseworkTemplateClient.liveValue

        @Test("自分を編集者として書くと、サーバーに同じ内容で保存される")
        func upsertOwnEditorStoresEditor() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let editor = TemplateFixture.editor(group.own.id)
            try await group.signIn(as: group.own)

            // Act

            try await client.upsertEditor(editor, TemplateFixture.templateId, group.cohabitantId)

            // Assert

            let path = group.templateEditorPath(TemplateFixture.templateId, group.own.id)
            let actual = try await group.firestoreEmulator.document(at: path)
            #expect(try actual == group.templateEditorDocument(TemplateFixture.templateId, editor))
        }

        @Test("自分を編集者から外すと、サーバーから無くなる")
        func removeOwnEditorDeletesEditor() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.firestoreEmulator.write([
                group.templateEditorDocument(TemplateFixture.templateId, TemplateFixture.editor(group.own.id)),
            ])
            try await group.signIn(as: group.own)

            // Act

            try await client.removeEditor(group.own.id, TemplateFixture.templateId, group.cohabitantId)

            // Assert

            let path = group.templateEditorPath(TemplateFixture.templateId, group.own.id)
            #expect(try await group.firestoreEmulator.document(at: path) == nil)
        }

        @Test("同居人を編集者として書くと拒否され、何も保存されない")
        func upsertPartnerEditorIsRejected() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.upsertEditor(
                    TemplateFixture.editor(group.partner.id),
                    TemplateFixture.templateId,
                    group.cohabitantId
                )
            }

            // Assert

            #expect(firestoreErrorCode(of: error) == .permissionDenied)
            let path = group.templateEditorPath(TemplateFixture.templateId, group.partner.id)
            #expect(try await group.firestoreEmulator.document(at: path) == nil)
        }

        @Test("同居人を編集者から外すと拒否され、同居人の編集者のドキュメントは残る")
        func removePartnerEditorIsRejected() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            let partnerEditor = try group.templateEditorDocument(
                TemplateFixture.templateId,
                TemplateFixture.editor(group.partner.id)
            )
            try await group.firestoreEmulator.write([partnerEditor])
            try await group.signIn(as: group.own)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.removeEditor(group.partner.id, TemplateFixture.templateId, group.cohabitantId)
            }

            // Assert

            #expect(firestoreErrorCode(of: error) == .permissionDenied)
            #expect(try await group.firestoreEmulator.document(at: partnerEditor.path) == partnerEditor)
        }

    }

}
