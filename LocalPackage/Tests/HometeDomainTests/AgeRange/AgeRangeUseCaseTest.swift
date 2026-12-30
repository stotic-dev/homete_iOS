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
    func requestOnceIfRequired(isEligible: Bool, isRequired: Bool, expected: [[Int]]) async {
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

        await sut.requestOnceIfRequired()

        // Assert

        let actual = await requestedAgeGates.values
        #expect(actual == expected)
    }

    @Test("起動ごとに1回だけ求め、2回目からは求めない")
    func requestOnceIfRequired_calledTwice_requestsOnce() async {
        // Arrange
        let requestedAgeGates = TestLockedArray<[Int]>()
        let sut = makeRequiredSUT(requestAgeRange: { await requestedAgeGates.append($0) })

        // Act

        await sut.requestOnceIfRequired()
        await sut.requestOnceIfRequired()

        // Assert

        let actual = await requestedAgeGates.values
        #expect(actual == [[13, 16, 18]])
    }

    @Test("起動時の呼び出しより先に待ち始めても、求めるのは1回だけ")
    func waitUntilLaunchRequestFinished_beforeRequest_requestsOnce() async {
        // Arrange
        let requestedAgeGates = TestLockedArray<[Int]>()
        let sut = makeRequiredSUT(requestAgeRange: { await requestedAgeGates.append($0) })

        // Act

        await sut.waitUntilLaunchRequestFinished()
        await sut.requestOnceIfRequired()

        // Assert

        let actual = await requestedAgeGates.values
        #expect(actual == [[13, 16, 18]])
    }

    @Test("求めている途中から待ち始めたら、求め終わる（シートが閉じる）まで待つ")
    func waitUntilLaunchRequestFinished_duringRequest_waitsUntilFinished() async {
        // Arrange
        let gate = TestGate()
        let events = TestLockedArray<String>()
        let sut = makeRequiredSUT(requestAgeRange: { _ in
            await gate.wait()
            await events.append("requestFinished")
        })
        let launchRequest = Task { await sut.requestOnceIfRequired() }
        await gate.waitUntilArrived()

        // Act

        let waiter = Task {
            await sut.waitUntilLaunchRequestFinished()
            await events.append("waitFinished")
        }
        gate.open()
        await waiter.value
        await launchRequest.value

        // Assert

        let actual = await events.values
        #expect(actual == ["requestFinished", "waitFinished"])
    }

}

private func makeRequiredSUT(requestAgeRange: @Sendable @escaping ([Int]) async -> Void) -> AgeRangeUseCase {
    AgeRangeUseCase(
        client: .init(
            isEligibleForAgeFeatures: { true },
            isDeclaredAgeRangeRequired: { true },
            requestAgeRange: requestAgeRange
        )
    )
}
