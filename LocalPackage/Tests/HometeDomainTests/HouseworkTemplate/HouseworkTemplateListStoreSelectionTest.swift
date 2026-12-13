//
//  HouseworkTemplateListStoreSelectionTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

/// 選んでいるテンプレートが変わったことを、`onSelectedTemplateIdChange`で知らせるか
@MainActor
struct HouseworkTemplateListStoreSelectionTest {

    private nonisolated static let inputCohabitantId = "cohabitantId"

    @Test("configureで先頭のテンプレートを選ぶと、選ぶ前と後のIDを知らせる")
    func configureNotifiesSelection() async throws {
        // Arrange

        let notified = TestBox<[Change]>(value: [])
        let store = HouseworkTemplateListStore(
            houseworkTemplateClient: .init(
                fetchTemplates: { _ in [.init(templateId: "first", name: "テンプレ")] }
            )
        )
        store.onSelectedTemplateIdChange = { notified.value.append(.init(oldValue: $0, newValue: $1)) }

        // Act

        try await store.configure(cohabitantId: Self.inputCohabitantId)

        // Assert

        #expect(notified.value == [.init(oldValue: nil, newValue: "first")])

        // Cleanup

        await store.stopObservingItems()
    }

    @Test("テンプレートが無い状態でTemplatesリスナーから受け取ると、選ぶ前と後のIDを知らせる")
    func templatesListenerNotifiesSelection() async throws {
        // Arrange

        let notified = TestBox<[Change]>(value: [])
        let (templatesStream, templatesContinuation) = AsyncStream<[HouseworkTemplateMeta]>.makeStream()
        let store = HouseworkTemplateListStore(
            houseworkTemplateClient: .init(
                fetchTemplates: { _ in [] },
                addTemplatesSnapshotListener: { _, _ in templatesStream }
            )
        )
        try await store.configure(cohabitantId: Self.inputCohabitantId)

        // Act

        await withCheckedContinuation { continuation in
            store.onSelectedTemplateIdChange = {
                notified.value.append(.init(oldValue: $0, newValue: $1))
                continuation.resume()
            }
            templatesContinuation.yield([.init(templateId: "newTemplate", name: "新規テンプレ")])
        }

        // Assert

        #expect(notified.value == [.init(oldValue: nil, newValue: "newTemplate")])

        // Cleanup

        templatesContinuation.finish()
    }

}

private struct Change: Equatable {

    let oldValue: String?
    let newValue: String?

}
