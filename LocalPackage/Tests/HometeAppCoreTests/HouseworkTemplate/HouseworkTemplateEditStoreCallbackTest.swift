//
//  HouseworkTemplateEditStoreCallbackTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

/// 編集中のメンバー・バージョンの変化を、コールバックで知らせるか
@MainActor
struct HouseworkTemplateEditStoreCallbackTest {

    private static let templateId = "templateId"
    private static let cohabitantId = "cohabitantId"
    private static let userId = "own"

    @Test("Meta versionリスナーで受け取ると、受け取ったバージョンを知らせる")
    func versionChangeNotified() async throws {
        // Arrange

        let notified = TestBox<[Int]>(value: [])
        let (versionStream, versionContinuation) = AsyncStream<Int>.makeStream()
        let store = HouseworkTemplateEditStore(
            houseworkTemplateClient: .init(addMetaVersionSnapshotListener: { _, _, _ in versionStream })
        )
        try await startEditing(store)

        // Act

        await withCheckedContinuation { continuation in
            store.onVersionChange = {
                notified.value.append($0)
                continuation.resume()
            }
            versionContinuation.yield(3)
        }

        // Assert

        #expect(notified.value == [3])

        // Cleanup

        versionContinuation.finish()
        await stopEditing(store)
    }

    @Test("Editorsリスナーで受け取ると、自分を除いた編集者を知らせる")
    func editorsChangeNotified() async throws {
        // Arrange

        let now = Date(timeIntervalSince1970: 1_767_236_400)
        let partner = HouseworkTemplateEditor(userId: "partner", updatedAt: now, expiredAt: now.addingTimeInterval(300))
        let own = HouseworkTemplateEditor(userId: Self.userId, updatedAt: now, expiredAt: now.addingTimeInterval(300))
        let notified = TestBox<[[HouseworkTemplateEditor]]>(value: [])
        let (editorsStream, editorsContinuation) = AsyncStream<[HouseworkTemplateEditor]>.makeStream()
        let store = HouseworkTemplateEditStore(
            houseworkTemplateClient: .init(addEditorsSnapshotListener: { _, _, _ in editorsStream })
        )
        try await startEditing(store)

        // Act

        await withCheckedContinuation { continuation in
            store.onEditorsChange = {
                notified.value.append($0)
                continuation.resume()
            }
            editorsContinuation.yield([own, partner])
        }

        // Assert

        #expect(notified.value == [[partner]])

        // Cleanup

        editorsContinuation.finish()
        await stopEditing(store)
    }

}

private extension HouseworkTemplateEditStoreCallbackTest {

    func startEditing(_ store: HouseworkTemplateEditStore) async throws {
        try await store.startEditing(
            templateId: Self.templateId,
            cohabitantId: Self.cohabitantId,
            userId: Self.userId,
            now: Date(timeIntervalSince1970: 1_767_236_400),
            keepaliveInterval: 3600
        )
    }

    func stopEditing(_ store: HouseworkTemplateEditStore) async {
        await store.stopEditing(templateId: Self.templateId, cohabitantId: Self.cohabitantId, userId: Self.userId)
    }

}
