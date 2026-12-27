//
//  HouseworkPostponePlanRequestTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeModel
import Testing

// MARK: - お願い

extension HouseworkPostponePlanTest.RequestCase {

    static let request = HouseworkRequest(
        requesteeId: "partner",
        requesterId: "own",
        requestedAt: .previewDate(year: 2026, month: 1, day: 10, hour: 9)
    )

    @Test("お願いした単発の家事は、同じドキュメントのままお願いを残し、お願いは書かない")
    func make_requestedSingleItem_keepsRequestWithoutWritingIt() {
        // Arrange
        let target = HouseworkItem.makeForTest(
            id: "1",
            indexedDate: HouseworkPostponePlanTest.sourceDate,
            title: "洗濯",
            request: Self.request
        )
        let expected = HouseworkPostponePlan(
            writes: [
                .makeForTest(
                    id: "1",
                    indexedDate: HouseworkPostponePlanTest.destinationDate,
                    title: "洗濯",
                    postponedFrom: .init(value: HouseworkPostponePlanTest.sourceDate),
                    request: Self.request
                ),
            ],
            outcome: .moved,
            conflictingTitle: nil
        )

        // Act
        let actual = HouseworkPostponePlan.make(
            target: target,
            isRegistered: true,
            destination: HouseworkPostponePlanTest.destinationDate,
            storedItems: .makeMultiDateList(items: [target]),
            templateContext: .init(metadata: nil, houseworkTemplate: []),
            now: HouseworkPostponePlanTest.now,
            calendar: .japanese,
            newItemId: "newId"
        )

        // Assert
        #expect(actual == expected)
        #expect(!actual.writesRequest)
    }

    @Test("お願いしたテンプレートの家事を単発の家事として移すと、お願いを元の日の記録から外し、まわす先の家事へ引き継ぐ")
    func make_requestedTemplateItemMoved_carriesRequestToCopy() {
        // Arrange
        let target = HouseworkItem.makeForTest(
            id: "1",
            indexedDate: HouseworkPostponePlanTest.sourceDate,
            title: "お皿洗い",
            point: 10,
            templateHouseworkItemId: HouseworkPostponePlanTest.templateItemId,
            createdAt: .previewDate(year: 2026, month: 1, day: 10),
            request: Self.request
        )
        let expected = HouseworkPostponePlan(
            writes: [
                .makeForTest(
                    id: "1",
                    indexedDate: HouseworkPostponePlanTest.sourceDate,
                    title: "お皿洗い",
                    point: 10,
                    state: .notTodo,
                    templateHouseworkItemId: HouseworkPostponePlanTest.templateItemId,
                    createdAt: .previewDate(year: 2026, month: 1, day: 10),
                    postponedTo: .init(value: HouseworkPostponePlanTest.destinationDate)
                ),
                .makeForTest(
                    id: "newId",
                    indexedDate: HouseworkPostponePlanTest.destinationDate,
                    title: "お皿洗い",
                    point: 10,
                    createdAt: HouseworkPostponePlanTest.now,
                    postponedFrom: .init(value: HouseworkPostponePlanTest.sourceDate),
                    request: Self.request
                ),
            ],
            outcome: .moved,
            conflictingTitle: nil
        )

        // Act
        let actual = HouseworkPostponePlan.make(
            target: target,
            isRegistered: true,
            destination: HouseworkPostponePlanTest.destinationDate,
            storedItems: .makeMultiDateList(items: [target]),
            templateContext: .init(metadata: nil, houseworkTemplate: []),
            now: HouseworkPostponePlanTest.now,
            calendar: .japanese,
            newItemId: "newId"
        )

        // Assert
        #expect(actual == expected)
        #expect(actual.writesRequest)
    }

    @Test("お願いしたテンプレートの家事を、テンプレートから出ている未登録の家事にまとめると、まとめた先をお願い付きで作る")
    func make_requestedTemplateItemMergedIntoUnregistered_createsDestinationWithRequest() {
        // Arrange
        let target = HouseworkItem.makeForTest(
            id: "1",
            indexedDate: HouseworkPostponePlanTest.sourceDate,
            title: "お皿洗い",
            point: 10,
            templateHouseworkItemId: HouseworkPostponePlanTest.templateItemId,
            createdAt: .previewDate(year: 2026, month: 1, day: 10),
            request: Self.request
        )
        let expected = HouseworkPostponePlan(
            writes: [
                .makeForTest(
                    id: "1",
                    indexedDate: HouseworkPostponePlanTest.sourceDate,
                    title: "お皿洗い",
                    point: 10,
                    state: .notTodo,
                    templateHouseworkItemId: HouseworkPostponePlanTest.templateItemId,
                    createdAt: .previewDate(year: 2026, month: 1, day: 10),
                    postponedTo: .init(value: HouseworkPostponePlanTest.destinationDate)
                ),
                .makeForTest(
                    id: "template-template1-20260111",
                    indexedDate: HouseworkPostponePlanTest.destinationDate,
                    title: "お皿洗い",
                    point: 10,
                    templateHouseworkItemId: HouseworkPostponePlanTest.templateItemId,
                    createdAt: HouseworkPostponePlanTest.now,
                    request: Self.request
                ),
            ],
            outcome: .merged,
            conflictingTitle: nil
        )

        // Act
        let actual = HouseworkPostponePlan.make(
            target: target,
            isRegistered: true,
            destination: HouseworkPostponePlanTest.destinationDate,
            storedItems: .makeMultiDateList(items: [target]),
            templateContext: HouseworkPostponePlanTest.sundayTemplate,
            now: HouseworkPostponePlanTest.now,
            calendar: .japanese,
            newItemId: "newId"
        )

        // Assert
        #expect(actual == expected)
        #expect(actual.writesRequest)
    }

    @Test("お願いしたテンプレートの家事を、登録済みの家事にまとめると、まとめた先は書き換えず、お願いは元の日の記録から外す")
    func make_requestedTemplateItemMergedIntoRegistered_leavesDestinationAsIs() {
        // Arrange
        let target = HouseworkItem.makeForTest(
            id: "1",
            indexedDate: HouseworkPostponePlanTest.sourceDate,
            title: "お皿洗い",
            point: 10,
            templateHouseworkItemId: HouseworkPostponePlanTest.templateItemId,
            createdAt: .previewDate(year: 2026, month: 1, day: 10),
            request: Self.request
        )
        let registeredOnDestination = HouseworkItem.makeForTest(
            id: "2",
            indexedDate: HouseworkPostponePlanTest.destinationDate,
            title: "お皿洗い",
            point: 10,
            templateHouseworkItemId: HouseworkPostponePlanTest.templateItemId,
            createdAt: .previewDate(year: 2026, month: 1, day: 10)
        )
        let expected = HouseworkPostponePlan(
            writes: [
                .makeForTest(
                    id: "1",
                    indexedDate: HouseworkPostponePlanTest.sourceDate,
                    title: "お皿洗い",
                    point: 10,
                    state: .notTodo,
                    templateHouseworkItemId: HouseworkPostponePlanTest.templateItemId,
                    createdAt: .previewDate(year: 2026, month: 1, day: 10),
                    postponedTo: .init(value: HouseworkPostponePlanTest.destinationDate)
                ),
            ],
            outcome: .merged,
            conflictingTitle: nil
        )

        // Act
        let actual = HouseworkPostponePlan.make(
            target: target,
            isRegistered: true,
            destination: HouseworkPostponePlanTest.destinationDate,
            storedItems: .makeMultiDateList(items: [target, registeredOnDestination]),
            templateContext: HouseworkPostponePlanTest.sundayTemplate,
            now: HouseworkPostponePlanTest.now,
            calendar: .japanese,
            newItemId: "newId"
        )

        // Assert
        #expect(actual == expected)
    }

}
