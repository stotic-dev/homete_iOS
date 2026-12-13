//
//  HouseworkCommandTest.swift
//  hometeTests
//

@testable import HometeDomain
import Testing

struct HouseworkCommandTest {

    @Test(
        "前提として送る状態は、登録済みの家事なら手元の状態、まだ登録されていない家事なら未完了にする",
        arguments: [
            (HouseworkState.completed, true, HouseworkState.completed),
            (.notTodo, true, .notTodo),
            (.incomplete, true, .incomplete),
            (.completed, false, .incomplete),
        ]
    )
    func expectedState(state: HouseworkState, isRegistered: Bool, expected: HouseworkState) {
        // Arrange

        let item = HouseworkItem.makeForTest(id: 1, state: state)

        // Act

        let actual = ExpectedStates(
            completion: HouseworkCompletionCommand(
                item: item,
                isRegistered: isRegistered,
                executors: [],
                effort: .normal
            ).expectedState,
            skip: HouseworkSkipCommand(item: item, isRegistered: isRegistered).expectedState
        )

        // Assert

        #expect(actual == ExpectedStates(completion: expected, skip: expected))
    }

}

private struct ExpectedStates: Equatable {

    let completion: HouseworkState
    let skip: HouseworkState

}
