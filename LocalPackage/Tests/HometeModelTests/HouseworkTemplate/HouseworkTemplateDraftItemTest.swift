//
//  HouseworkTemplateDraftItemTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeModel
import Testing

struct HouseworkTemplateDraftItemTest {

    @Test("毎週の家事は、表示順で最初に登録されている曜日のものを返す")
    func weeklyItemFromFirstDisplayedDay() {
        // Arrange

        let mondayItem = HouseworkTemplateDraftTest.makeItem(id: "laundry", updatedAt: Date(timeIntervalSince1970: 1))
        let fridayItem = HouseworkTemplateDraftTest.makeItem(id: "laundry", updatedAt: Date(timeIntervalSince1970: 2))
        let draft = HouseworkTemplateDraft(days: [.friday: [fridayItem], .monday: [mondayItem]])

        // Act

        let actual = draft.item(for: .init(id: "laundry"))

        // Assert

        #expect(actual == mondayItem)
    }

    @Test("毎月の家事は、毎月の家事の中から返す")
    func monthlyItem() {
        // Arrange

        let rentItem = HouseworkTemplateDraftTest.makeItem(id: "rent")
        let draft = HouseworkTemplateDraft(monthlyItems: [.init(item: rentItem, rule: .dayOfMonth(25))])

        // Act

        let actual = draft.item(for: .init(id: "rent"))

        // Assert

        #expect(actual == rentItem)
    }

    @Test("どこにも登録されていなければnilを返す")
    func missingItem() {
        // Arrange

        let draft = HouseworkTemplateDraft(days: [.monday: [HouseworkTemplateDraftTest.makeItem(id: "laundry")]])

        // Act

        let actual = draft.item(for: .init(id: "unknown"))

        // Assert

        #expect(actual == nil)
    }

}
