//
//  HouseworkBoardDateBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事ボードの日付の一覧・カレンダーで、選べる範囲の外の日を選ぶ
@MainActor
struct HouseworkBoardDateBehaviorTests {

    @Test("日付の一覧の端に並ぶ、保存期間の外の日は選べない")
    func selectDateOutsideStorageRejected() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("selectDate", ["date": "2025-11-29"])
        }

        // Assert

        let expected = IntrospectionError(
            code: .invalidArguments,
            message: "date 2025-11-29 は選べません（2025-12-02〜2026-01-08）"
        )
        #expect(error == expected)
    }

    @Test("カレンダーでは、8日先の日は選べない")
    func selectCalendarDateTooFarRejected() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoard)
        try driver.perform("openCalendar")

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("selectCalendarDate", ["date": "2026-01-09"])
        }

        // Assert

        let expected = IntrospectionError(
            code: .invalidArguments,
            message: "date 2026-01-09 は選べません（2025-12-02〜2026-01-08）"
        )
        #expect(error == expected)
    }

}
