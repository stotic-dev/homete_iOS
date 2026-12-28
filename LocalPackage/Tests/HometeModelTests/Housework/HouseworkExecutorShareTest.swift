//
//  HouseworkExecutorShareTest.swift
//  LocalPackage
//

@testable import HometeModel
import Testing

struct HouseworkExecutorShareTest {

    @Test(
        "割合をポイントに換算すると、切り捨てた残りを小数部分が大きい人から配り、同じなら並びが早い人へ配る",
        arguments: [
            // 10ptを33:67で配ると3.3と6.7。残りの1ptは小数部分が大きい2人目へ
            (
                shares: [HouseworkExecutorShare(userId: "a", percentage: 33), .init(userId: "b", percentage: 67)],
                totalPoint: 10,
                expected: [
                    HouseworkExecutor(userId: "a", percentage: 33, point: 3),
                    .init(userId: "b", percentage: 67, point: 7),
                ]
            ),
            // 5ptを50:50で配ると2.5ずつ。小数部分が同じなので、残りの1ptは1人目へ
            (
                shares: [.init(userId: "a", percentage: 50), .init(userId: "b", percentage: 50)],
                totalPoint: 5,
                expected: [.init(userId: "a", percentage: 50, point: 3), .init(userId: "b", percentage: 50, point: 2)]
            ),
            (
                shares: [.init(userId: "a", percentage: 100)],
                totalPoint: 12,
                expected: [.init(userId: "a", percentage: 100, point: 12)]
            ),
        ]
    )
    func executors(shares: [HouseworkExecutorShare], totalPoint: Int, expected: [HouseworkExecutor]) {
        // Act

        let actual = HouseworkExecutorShare.executors(shares, totalPoint: totalPoint)

        // Assert

        #expect(actual == expected)
    }

    @Test("割合の合計が100でなくても、合計に対する比で配り、ポイントの合計を配るポイントとそろえる")
    func executors_totalPercentageNot100() {
        // Act

        // 10ptを1:3で配ると2.5と7.5。小数部分が同じなので、残りの1ptは1人目へ
        let actual = HouseworkExecutorShare.executors(
            [.init(userId: "a", percentage: 10), .init(userId: "b", percentage: 30)],
            totalPoint: 10
        )

        // Assert

        let expected = [
            HouseworkExecutor(userId: "a", percentage: 10, point: 3),
            .init(userId: "b", percentage: 30, point: 7),
        ]
        #expect(actual == expected)
    }

}
