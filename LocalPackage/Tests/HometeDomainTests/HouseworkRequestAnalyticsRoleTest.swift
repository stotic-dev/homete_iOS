//
//  HouseworkRequestAnalyticsRoleTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

struct HouseworkRequestAnalyticsRoleTest {

    /// はなこ（original）がたろう（requester）にお願いし、たろうがじろう（requestee）にお願いし直した
    private let request = HouseworkRequest(
        requesteeId: "jiro",
        requesterId: "taro",
        requestedAt: Date(timeIntervalSince1970: 0),
        originalRequesterId: "hanako"
    )

    @Test(
        "操作した人とお願いとの関係を、お願いされた人・お願いした人・それ以外に分ける",
        arguments: [
            ("jiro", HouseworkRequestAnalyticsRole.requestee),
            ("taro", .requester),
            ("hanako", .requester),
            ("saburo", .other),
        ]
    )
    func initRequestOperator(operatorId: String, expected: HouseworkRequestAnalyticsRole) {
        // Act
        let actual = HouseworkRequestAnalyticsRole(request: request, operatorId: operatorId)

        // Assert
        #expect(actual == expected)
    }

}
