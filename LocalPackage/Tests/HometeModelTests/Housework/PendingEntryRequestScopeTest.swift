//
//  PendingEntryRequestScopeTest.swift
//  LocalPackage
//

@testable import HometeModel
import Testing

struct PendingEntryRequestScopeTest {

    @Test("登録予定が無ければ、お願いできる家事は無い")
    func empty_returnsNone() {
        // Arrange
        let entries: [PendingEntry] = []

        // Act
        let actual = entries.requestScope

        // Assert
        #expect(actual == .none)
    }

    @Test("くり返す家事だけなら、お願いできる家事は無い")
    func recurringOnly_returnsNone() {
        // Arrange
        let entries = [Self.entry(id: "1", recurrence: .weekly([.monday]))]

        // Act
        let actual = entries.requestScope

        // Assert
        #expect(actual == .none)
    }

    @Test("その日の家事だけなら、すべてお願いする")
    func oneOffOnly_returnsAll() {
        // Arrange
        let entries = [Self.entry(id: "1", recurrence: nil), Self.entry(id: "2", recurrence: nil)]

        // Act
        let actual = entries.requestScope

        // Assert
        #expect(actual == .all)
    }

    @Test("その日の家事とくり返す家事が混ざっていれば、その日の家事だけをお願いする")
    func mixed_returnsOneOffOnly() {
        // Arrange
        let entries = [Self.entry(id: "1", recurrence: nil), Self.entry(id: "2", recurrence: .weekly([.monday]))]

        // Act
        let actual = entries.requestScope

        // Assert
        #expect(actual == .oneOffOnly)
    }

}

private extension PendingEntryRequestScopeTest {

    static func entry(id: String, recurrence: HouseworkRecurrence?) -> PendingEntry {
        .init(
            source: .queued(entryId: id),
            title: "ゴミ出し",
            point: 10,
            recurrence: recurrence,
            savesAsFrequent: false,
            categoryId: nil
        )
    }

}
