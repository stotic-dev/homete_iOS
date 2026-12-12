//
//  HouseworkAnalyticsExecutorTypeTest.swift
//  LocalPackage
//

@testable import HometeDomain
import Testing

struct HouseworkAnalyticsExecutorTypeTest {

    @Test(
        "操作した本人が担当者に含まれるかどうかで、担当者の組み合わせを判定する",
        arguments: [
            (["reporter"], HouseworkAnalyticsExecutorType.ownOnly),
            (["other"], .others),
            (["other", "another"], .others),
            (["reporter", "other"], .shared),
            // 担当者を送らないとサーバーが本人だけを担当者にする
            ([], .ownOnly),
        ]
    )
    func init_executors_returnsType(
        userIds: [String],
        expected: HouseworkAnalyticsExecutorType
    ) {
        // Act
        let actual = HouseworkAnalyticsExecutorType(executorIds: userIds, reporterId: "reporter")

        // Assert
        #expect(actual == expected)
    }

}
