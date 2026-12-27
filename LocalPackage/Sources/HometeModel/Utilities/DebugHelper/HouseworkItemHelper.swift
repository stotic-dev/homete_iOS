//
//  HouseworkItemHelper.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/10/02.
//

import Foundation

#if DEBUG

public extension HouseworkItem {

    static func makeForTest(
        id: Int,
        indexedDate: Date = .now,
        title: String = "title",
        point: Int = 100,
        state: HouseworkState = .incomplete,
        executorId: String? = nil,
        executors: [HouseworkExecutor] = [],
        effort: HouseworkEffort = .normal,
        executedAt: Date? = nil,
        templateHouseworkItemId: HouseworkTemplateItem.ItemId? = nil,
        thanks: [String: HouseworkThanks] = [:],
        createdAt: Date? = nil,
        memo: HouseworkMemo? = nil,
        postponedFrom: HouseworkIndexedDate? = nil,
        postponedTo: HouseworkIndexedDate? = nil,
        images: [HouseworkImage]? = nil, // swiftlint:disable:this discouraged_optional_collection
        request: HouseworkRequest? = nil
    ) -> Self {
        .init(
            id: "id\(id.formatted())",
            indexedDate: .init(value: indexedDate),
            title: title,
            point: point,
            state: state,
            executors: executorId.map { [.solo(userId: $0, point: effort.boostedPoint(point))] } ?? executors,
            effort: effort,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            createdAt: createdAt,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: postponedTo,
            images: images,
            request: request
        )
    }

    static func makeForTest(
        id: String,
        indexedDate: Date = .now,
        title: String = "title",
        point: Int = 100,
        state: HouseworkState = .incomplete,
        executorId: String? = nil,
        executors: [HouseworkExecutor] = [],
        effort: HouseworkEffort = .normal,
        executedAt: Date? = nil,
        templateHouseworkItemId: HouseworkTemplateItem.ItemId? = nil,
        thanks: [String: HouseworkThanks] = [:],
        createdAt: Date? = nil,
        memo: HouseworkMemo? = nil,
        postponedFrom: HouseworkIndexedDate? = nil,
        postponedTo: HouseworkIndexedDate? = nil,
        images: [HouseworkImage]? = nil, // swiftlint:disable:this discouraged_optional_collection
        request: HouseworkRequest? = nil
    ) -> Self {
        .init(
            id: id,
            indexedDate: .init(value: indexedDate),
            title: title,
            point: point,
            state: state,
            executors: executorId.map { [.solo(userId: $0, point: effort.boostedPoint(point))] } ?? executors,
            effort: effort,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            createdAt: createdAt,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: postponedTo,
            images: images,
            request: request
        )
    }

    func updateProperties(
        indexedDate: HouseworkIndexedDate? = nil,
        title: String? = nil,
        point: Int? = nil,
        state: HouseworkState? = nil,
        executorId: String? = nil,
        executors: [HouseworkExecutor] = [],
        effort: HouseworkEffort? = nil,
        executedAt: Date? = nil,
        templateHouseworkItemId: HouseworkTemplateItem.ItemId? = nil,
        createdAt: Date? = nil,
        memo: HouseworkMemo? = nil
    ) -> HouseworkItem {
        let inputIndexedDate = indexedDate ?? self.indexedDate
        let inputTitle = title ?? self.title
        let inputPoint = point ?? self.point
        let inputState = state ?? self.state
        let inputEffort = effort ?? self.effort
        let inputExecutors = executorId
            .map { [.solo(userId: $0, point: inputEffort.boostedPoint(inputPoint))] } ?? executors
        let inputExecutedAt = executedAt
        let inputTemplateHouseworkItemId = templateHouseworkItemId ?? self.templateHouseworkItemId

        return .init(
            id: id,
            indexedDate: inputIndexedDate,
            title: inputTitle,
            point: inputPoint,
            state: inputState,
            executors: inputExecutors,
            effort: inputEffort,
            executedAt: inputExecutedAt,
            templateHouseworkItemId: inputTemplateHouseworkItemId,
            createdAt: createdAt ?? self.createdAt,
            memo: memo ?? self.memo
        )
    }

}

#endif
