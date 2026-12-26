//
//  ReminderSettingViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

@MainActor
struct ReminderSettingViewModelTest {

    let tasks = TaskTracker()
    /// Live Activityを受け取る設定（端末に保存している値）
    let isLiveActivityEnabled = TestBox(value: true)

    @Test("開くと、保存してあるふりかえり通知とお知らせの通知の設定を出す")
    func appeared() async {
        // Arrange

        let viewModel = makeViewModel(
            reminderClient: .init(loadSetting: { .init(isEnabled: false, hour: 22, minute: 30) }),
            topicClient: .init(loadIsEnabled: { false })
        )

        // Act

        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(
            setting: .init(isEnabled: false, hour: 22, minute: 30),
            isAnnouncementNotificationEnabled: false,
            liveActivityState: .init(isAvailable: true, isEnabled: true, areActivitiesEnabled: true)
        ))
    }

    @Test("ふりかえり通知をオフにすると、その場で表示を変えて保存する")
    func enabledChanged() async {
        // Arrange

        let saved = TestBox<[DailyCompletionReminderSetting]>(value: [])
        let viewModel = makeViewModel(reminderClient: .init(saveSetting: { saved.value.append($0) }))

        // Act

        viewModel.send(.enabledChanged(false))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(setting: .init(isEnabled: false, hour: 21, minute: 0)))
        #expect(saved.value == [.init(isEnabled: false, hour: 21, minute: 0)])
    }

    @Test("ふりかえり通知の時刻を変えると、その場で表示を変えて保存する")
    func timeChanged() async {
        // Arrange

        let saved = TestBox<[DailyCompletionReminderSetting]>(value: [])
        let viewModel = makeViewModel(reminderClient: .init(saveSetting: { saved.value.append($0) }))

        // Act

        viewModel.send(.timeChanged(hour: 20, minute: 15))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(setting: .init(isEnabled: true, hour: 20, minute: 15)))
        #expect(saved.value == [.init(isEnabled: true, hour: 20, minute: 15)])
    }

    @Test("お知らせの通知を素早く切り替えても、切り替えた順に保存する")
    func announcementChangedInOrder() async {
        // Arrange

        let saved = TestBox<[Bool]>(value: [])
        let viewModel = makeViewModel(topicClient: .init(saveIsEnabled: { saved.value.append($0) }))

        // Act

        viewModel.send(.announcementNotificationEnabledChanged(false))
        viewModel.send(.announcementNotificationEnabledChanged(true))
        viewModel.send(.announcementNotificationEnabledChanged(false))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(isAnnouncementNotificationEnabled: false))
        #expect(saved.value == [false, true, false])
    }

    @Test("Live Activityを切り替えると、その場で表示を変えて保存し、保存した後の状態を出す")
    func liveActivityChanged() async {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.liveActivityEnabledChanged(false))
        let changed = viewModel.state
        await tasks.waitUntilIdle()

        // Assert

        let expected = DailyCompletionReminderSettingViewModel.State(
            liveActivityState: .init(isAvailable: true, isEnabled: false, areActivitiesEnabled: true)
        )
        #expect(changed == expected)
        #expect(viewModel.state == expected)
        #expect(isLiveActivityEnabled.value == false)
    }

    @Test("Live Activityの案内で「設定を開く」を押すと、設定アプリを開く")
    func openSystemSettings() {
        // Arrange

        let openedCount = TestBox(value: 0)
        let viewModel = makeViewModel(openSystemSettings: { openedCount.value += 1 })

        // Act

        viewModel.send(.openSystemSettingsTapped)

        // Assert

        #expect(viewModel.state == .init())
        #expect(openedCount.value == 1)
    }

}

private extension ReminderSettingViewModelTest {

    func makeViewModel(
        reminderClient: DailyCompletionReminderClient = .init(),
        topicClient: AnnouncementTopicClient = .init(),
        openSystemSettings: @escaping @MainActor () -> Void = {}
    ) -> DailyCompletionReminderSettingViewModel {
        DailyCompletionReminderSettingViewModel(
            dailyCompletionReminderUseCase: .init(client: reminderClient),
            announcementTopicUseCase: .init(client: topicClient),
            thanksLiveActivityUseCase: makeLiveActivityUseCase(),
            openSystemSettings: openSystemSettings,
            calendar: .japanese,
            now: { .previewDate(year: 2026, month: 1, day: 1) },
            tasks: tasks
        )
    }

    /// 日本時間で、Live Activityに対応している端末のUseCase
    func makeLiveActivityUseCase() -> ThanksLiveActivityUseCase {
        let isEnabled = isLiveActivityEnabled
        return ThanksLiveActivityUseCase(
            liveActivityClient: .init(isSupported: { true }, areActivitiesEnabled: { true }),
            tokenClient: .previewValue,
            preferenceClient: .init(
                loadIsEnabled: { isEnabled.value },
                saveIsEnabled: { isEnabled.value = $0 }
            ),
            accountAuthClient: .previewValue,
            analyticsClient: .previewValue,
            dailyCompletionReminderUseCase: .init(client: .init()),
            timeZone: { TimeZone(identifier: "Asia/Tokyo") ?? .current }
        )
    }

}
