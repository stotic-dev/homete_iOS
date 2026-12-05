//
//  ThanksReminderProgressTest.swift
//  LocalPackage
//

@testable import HometeModel
import Testing

struct ThanksReminderProgressTest {

    @Test(
        "残りの数から、伝え終えた割合と伝え終えたかを求める",
        arguments: [
            (total: 4, remaining: 4, fraction: 0.0, isCompleted: false),
            (total: 4, remaining: 1, fraction: 0.75, isCompleted: false),
            (total: 4, remaining: 0, fraction: 1.0, isCompleted: true),
        ]
    )
    func fractionAndCompletion(total: Int, remaining: Int, fraction: Double, isCompleted: Bool) {
        // Arrange

        let progress = ThanksReminderProgress(totalCount: total, remainingCount: remaining)

        // Act & Assert

        #expect((progress.fraction, progress.isCompleted) == (fraction, isCompleted))
    }

    @Test("分母が0なら伝え終えたものとして扱う")
    func zeroTotal() {
        // Arrange

        let progress = ThanksReminderProgress(totalCount: 0, remainingCount: 0)

        // Act & Assert

        #expect((progress.fraction, progress.isCompleted) == (1, true))
    }

    @Test(
        "範囲外の残りの数は、分母の範囲に収めて出す",
        arguments: [
            (remaining: 5, expected: 3),
            (remaining: -1, expected: 0),
        ]
    )
    func clampRemaining(remaining: Int, expected: Int) {
        // Arrange

        let progress = ThanksReminderProgress(totalCount: 3, remainingCount: remaining)

        // Act

        let actual = progress.displayRemainingCount

        // Assert

        #expect(actual == expected)
    }

}
