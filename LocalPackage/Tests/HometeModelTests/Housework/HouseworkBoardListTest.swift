//
//  HouseworkBoardListTest.swift
//  hometeTests
//
//  Created by 佐藤汰一 on 2025/10/02.
//

import Foundation
@testable import HometeModel
import Testing

struct HouseworkBoardListTest {

    private static let calendar = Calendar.autoupdatingCurrent

    @Test(
        "選択している日付のみを家事ボードに表示する",
        arguments: [
            Date.now,
            Date.distantFuture,
            Date.distantPast,
        ]
    )
    func initialize(selectTime: Date) {
        // Arrange
        let inputSelectedDateItemList: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: selectTime),
            .makeForTest(id: 2, indexedDate: selectTime),
        ]
        let inputUnselectedDateItemList: [HouseworkItem] = [
            .makeForTest(
                id: 1,
                indexedDate: Self.calendar.date(bySetting: .day, value: -3, of: .now) ?? .now
            ),
        ]
        let inputList: [DailyHouseworkList] = [
            .makeForTest(items: inputSelectedDateItemList),
            .makeForTest(items: inputUnselectedDateItemList),
        ]

        // Act
        let actual = HouseworkBoardList(
            dailyList: inputList,
            selectedDateTemplate: nil,
            selectedDate: selectTime,
            calendar: .japanese
        )

        // Assert
        let expected = HouseworkBoardList(
            items: inputSelectedDateItemList.map { .init(
                originalItem: $0,
                isRegistered: true
            ) }
        )
        #expect(actual == expected)
    }

    @Test("テンプレートが無い日でも、別の日へまわしたテンプレートの家事の記録は家事ボードに出さない")
    func initialize_withoutTemplate_hidesPostponedRecord() {
        // Arrange
        let selectedDate = Date.previewDate(year: 2026, month: 1, day: 10)
        let laundry = HouseworkItem.makeForTest(id: 1, indexedDate: selectedDate, title: "洗濯")
        let postponedRecord = HouseworkItem.makeForTest(
            id: 2,
            indexedDate: selectedDate,
            title: "お皿洗い",
            state: .notTodo,
            templateHouseworkItemId: .init(id: "template1"),
            postponedTo: .init(value: .previewDate(year: 2026, month: 1, day: 11))
        )
        let expected = HouseworkBoardList(items: [.init(originalItem: laundry, isRegistered: true)])

        // Act
        let actual = HouseworkBoardList(
            dailyList: [.makeForTest(items: [laundry, postponedRecord])],
            selectedDateTemplate: nil,
            selectedDate: selectedDate,
            calendar: .japanese
        )

        // Assert
        #expect(actual == expected)
    }

    @Test("テンプレートがある日は、テンプレートから出した家事だけを未登録とし、登録済みのテンプレートの家事は登録済みとする")
    func initialize_withTemplate_marksOnlyTemplateItemsAsUnregistered() {
        // Arrange
        let selectedDate = Date.previewDate(year: 2026, month: 1, day: 1)
        let calendar = Calendar.japanese
        let laundry = HouseworkItem.makeForTest(id: "laundry", indexedDate: selectedDate, title: "洗濯")
        let registeredBath = HouseworkItem.makeForTest(
            id: "bath-today",
            indexedDate: selectedDate,
            title: "風呂掃除",
            templateHouseworkItemId: .init(id: "bath")
        )
        let template = HouseworkTemplateDay(
            dayOfWeek: .thursday,
            items: [
                .init(id: .init(id: "bath"), title: "風呂掃除", point: 15, updatedAt: selectedDate),
                .init(id: .init(id: "dishes"), title: "皿洗い", point: 10, updatedAt: selectedDate),
            ]
        )

        // Act
        let actual = HouseworkBoardList(
            dailyList: [.makeForTest(items: [laundry, registeredBath])],
            selectedDateTemplate: template,
            selectedDate: selectedDate,
            calendar: calendar
        )

        // Assert
        let expected = HouseworkBoardList(items: [
            .init(originalItem: laundry, isRegistered: true),
            .init(originalItem: registeredBath, isRegistered: true),
            .init(
                originalItem: .makeForTest(
                    id: "template-dishes-20260101",
                    indexedDate: selectedDate,
                    title: "皿洗い",
                    point: 10,
                    templateHouseworkItemId: .init(id: "dishes")
                ),
                isRegistered: false
            ),
        ])
        #expect(actual == expected)
    }

    @Test(
        "指定した状態にマッチする家事を取得する",
        arguments: HouseworkState.allCases
    )
    func items_match_state(expectedState: HouseworkState) {
        // Arrange
        let targetDate = Date.previewDate(year: 2026, month: 1, day: 1)
        let inputHouseworkItem = makeHouseworkItemListWithAllState(targetDate)
        let houseworkBoardList = HouseworkBoardList(
            dailyList: [.makeForTest(items: inputHouseworkItem)],
            selectedDateTemplate: nil,
            selectedDate: targetDate,
            calendar: .japanese
        )

        // Act
        let actual = houseworkBoardList.items(matching: expectedState)

        // Assert
        let expected: [HouseworkBoardItem] = inputHouseworkItem.filter { $0.state == expectedState }
            .map {
                .init(originalItem: $0, isRegistered: true)
            }
        #expect(actual == expected)
    }

}

private extension HouseworkBoardListTest {

    func makeHouseworkItemListWithAllState(_ date: Date) -> [HouseworkItem] {
        HouseworkState.allCases.enumerated().flatMap { index, state in
            (1 ... 3).map {
                HouseworkItem.makeForTest(
                    id: index + 1 + $0,
                    indexedDate: date,
                    state: state
                )
            }
        }
    }

}
