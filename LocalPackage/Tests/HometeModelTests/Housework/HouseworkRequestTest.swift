//
//  HouseworkRequestTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeModel
import Testing

struct HouseworkRequestTest {

    private let request = HouseworkRequest(
        requesteeId: "userC",
        requesterId: "userB",
        requestedAt: Date(timeIntervalSinceReferenceDate: 100),
        originalRequesterId: "userA"
    )

    @Test("最後にお願いし直した人も、最初にお願いした人も、お願いした人として扱う", arguments: ["userA", "userB"])
    func isRequested_requester_returnsTrue(userId: String) {
        // Act
        let actual = request.isRequested(by: userId)

        // Assert
        #expect(actual == true)
    }

    @Test("お願いされた人は、お願いした人として扱わない")
    func isRequested_requestee_returnsFalse() {
        // Act
        let actual = request.isRequested(by: "userC")

        // Assert
        #expect(actual == false)
    }

}
