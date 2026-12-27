//
//  AgeRangeUseCaseTest.swift
//  LocalPackage
//

@testable import HometeDomain
import Testing

struct AgeRangeUseCaseTest {

    @Test(
        "年齢に応じた機能の対象で、法令が年齢区分を求めているときだけ、13・16・18歳の区切りで共有を求める",
        arguments: [
            (isEligible: true, isRequired: true, expected: [[13, 16, 18]]),
            (isEligible: true, isRequired: false, expected: []),
            (isEligible: false, isRequired: true, expected: []),
            (isEligible: false, isRequired: false, expected: []),
        ]
    )
    func requestIfRequired(isEligible: Bool, isRequired: Bool, expected: [[Int]]) async {
        // Arrange
        let requestedAgeGates = TestLockedArray<[Int]>()
        let sut = AgeRangeUseCase(
            client: .init(
                isEligibleForAgeFeatures: { isEligible },
                isDeclaredAgeRangeRequired: { isRequired },
                requestAgeRange: { await requestedAgeGates.append($0) }
            )
        )

        // Act

        await sut.requestIfRequired()

        // Assert

        let actual = await requestedAgeGates.values
        #expect(actual == expected)
    }

}
