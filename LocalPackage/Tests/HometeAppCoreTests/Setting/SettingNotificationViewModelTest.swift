//
//  SettingNotificationViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

@MainActor
struct SettingNotificationViewModelTest {

    let tasks = TaskTracker()
    let events = TestBox<[AnalyticsEvent]>(value: [])
    let openedSettingsCount = TestBox(value: 0)

    @Test("開いたときに通知が許可されていれば、ふりかえり通知などの設定を出す")
    func appearedAuthorized() async {
        // Arrange

        let viewModel = makeViewModel(client: .init(isAuthorized: { true }))

        // Act

        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(isAuthorized: true))
        #expect(viewModel.reminder?.state == .init())
    }

    @Test("開いたときに通知が許可されていなければ、権限の案内を出す")
    func appearedNotAuthorized() async {
        // Arrange

        let viewModel = makeViewModel(client: .init(isAuthorized: { false }))

        // Act

        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(isAuthorized: false))
        #expect(viewModel.reminder == nil)
    }

    @Test("案内から許可を求めて許可されると、その場で設定に切り替える")
    func requestGranted() async {
        // Arrange

        let viewModel = makeViewModel(client: .init(
            requestAuthorization: { true },
            isAuthorizationDetermined: { false },
            isAuthorized: { false }
        ))
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.enableNotificationTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(isAuthorized: true))
        #expect(viewModel.reminder?.state == .init())
        #expect(events.value == [.notificationPermission(.permissionRequested(step: .setting, isGranted: true))])
    }

    @Test("案内から許可を求めて許可されなければ、前の画面へ戻る")
    func requestDenied() async {
        // Arrange

        let viewModel = makeViewModel(client: .init(
            requestAuthorization: { false },
            isAuthorizationDetermined: { false },
            isAuthorized: { false }
        ))
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.enableNotificationTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(isAuthorized: false, isDismissed: true))
        #expect(events.value == [.notificationPermission(.permissionRequested(step: .setting, isGranted: false))])
    }

    @Test("許可の可否がすでに決まっていれば、ダイアログを出さずに設定アプリの通知の設定を開く")
    func alreadyDetermined() async {
        // Arrange

        let viewModel = makeViewModel(client: .init(isAuthorizationDetermined: { true }, isAuthorized: { false }))
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.enableNotificationTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(isAuthorized: false))
        #expect(openedSettingsCount.value == 1)
        #expect(events.value == [.notificationPermission(.permissionRequested(step: .setting, isGranted: nil))])
    }

    @Test("案内で「あとで」を押すと、前の画面へ戻る")
    func skipped() async {
        // Arrange

        let viewModel = makeViewModel(client: .init(isAuthorized: { false }))
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.skipTapped)

        // Assert

        #expect(viewModel.state == .init(isAuthorized: false, isDismissed: true))
        #expect(events.value == [.notificationPermission(.skipped(step: .setting))])
    }

    @Test("設定アプリで通知を切って戻ってくると、権限の案内に切り替える")
    func becameActiveAfterRevoked() async {
        // Arrange

        let isAuthorized = TestBox(value: true)
        let viewModel = makeViewModel(client: .init(isAuthorized: { isAuthorized.value }))
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()
        isAuthorized.value = false

        // Act

        viewModel.send(.becameActive)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(isAuthorized: false))
        #expect(viewModel.reminder == nil)
    }

}

private extension SettingNotificationViewModelTest {

    func makeViewModel(client: NotificationPermissionClient) -> SettingNotificationViewModel {
        let events = events
        let openedSettingsCount = openedSettingsCount
        let tasks = tasks
        return SettingNotificationViewModel(
            notificationPermissionClient: client,
            analyticsClient: .init(log: { events.value.append($0) }),
            openNotificationSettings: { openedSettingsCount.value += 1 },
            makeReminder: {
                DailyCompletionReminderSettingViewModel(
                    dailyCompletionReminderUseCase: .init(client: .init()),
                    announcementTopicUseCase: .init(client: .init()),
                    thanksLiveActivityUseCase: AppDependencies.previewValue.thanksLiveActivityUseCase,
                    openSystemSettings: {},
                    calendar: .japanese,
                    now: { .previewDate(year: 2026, month: 1, day: 1) },
                    tasks: tasks
                )
            },
            tasks: tasks
        )
    }

}
