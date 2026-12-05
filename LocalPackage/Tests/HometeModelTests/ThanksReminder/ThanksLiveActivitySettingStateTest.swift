//
//  ThanksLiveActivitySettingStateTest.swift
//  LocalPackage
//

@testable import HometeModel
import Testing

struct ThanksLiveActivitySettingStateTest {

    struct Expected: Equatable {

        let suppressesDailyCompletionReminder: Bool
        let needsSystemPermission: Bool

    }

    @Test(
        "設定とOSの許可から、ふりかえり通知が届かないことと、OSの許可が要ることのどちらを知らせるかを決める",
        arguments: [
            (
                ThanksLiveActivitySettingState(isAvailable: true, isEnabled: true, areActivitiesEnabled: true),
                Expected(suppressesDailyCompletionReminder: true, needsSystemPermission: false)
            ),
            (
                ThanksLiveActivitySettingState(isAvailable: true, isEnabled: true, areActivitiesEnabled: false),
                Expected(suppressesDailyCompletionReminder: false, needsSystemPermission: true)
            ),
            (
                ThanksLiveActivitySettingState(isAvailable: true, isEnabled: false, areActivitiesEnabled: false),
                Expected(suppressesDailyCompletionReminder: false, needsSystemPermission: false)
            ),
            (
                ThanksLiveActivitySettingState(isAvailable: false, isEnabled: true, areActivitiesEnabled: true),
                Expected(suppressesDailyCompletionReminder: false, needsSystemPermission: false)
            ),
        ]
    )
    func notices(state: ThanksLiveActivitySettingState, expected: Expected) {
        // Act
        let actual = Expected(
            suppressesDailyCompletionReminder: state.suppressesDailyCompletionReminder,
            needsSystemPermission: state.needsSystemPermission
        )

        // Assert
        #expect(actual == expected)
    }

}
