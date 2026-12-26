//
//  OnboardingNotificationGuideViewModelTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct OnboardingNotificationGuideViewModelTest {

    @Test("「通知をオンにする」を押して許可されたら、案内したことを記録してデバイスを登録し、次へ進む")
    func enableTapped_granted() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init(isNotificationGranted: true))
        let nextCount = TestBox(value: 0)
        let sut = makeSUT(fixture, nextCount: nextCount)

        // Act
        sut.send(.enableTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = NotificationGuideResult(fixture, sut: sut, nextCount: nextCount)
        #expect(actual == .init(
            state: .init(),
            calls: [.saveHasGuided(true), .requestAuthorization, .registerForRemoteNotifications],
            nextCount: 1,
            events: [.notificationPermission(.permissionRequested(step: .onboarding, isGranted: true))]
        ))
    }

    @Test("「通知をオンにする」を押して許可されなくても、記録して次へ進む")
    func enableTapped_denied() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init(isNotificationGranted: false))
        let nextCount = TestBox(value: 0)
        let sut = makeSUT(fixture, nextCount: nextCount)

        // Act
        sut.send(.enableTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = NotificationGuideResult(fixture, sut: sut, nextCount: nextCount)
        #expect(actual == .init(
            state: .init(),
            calls: [.saveHasGuided(true), .requestAuthorization],
            nextCount: 1,
            events: [.notificationPermission(.permissionRequested(step: .onboarding, isGranted: false))]
        ))
    }

    @Test("「あとで」を押したら、権限をリクエストせず案内したことだけを記録して次へ進む")
    func skipTapped() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nextCount = TestBox(value: 0)
        let sut = makeSUT(fixture, nextCount: nextCount)

        // Act
        sut.send(.skipTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = NotificationGuideResult(fixture, sut: sut, nextCount: nextCount)
        #expect(actual == .init(
            state: .init(),
            calls: [.saveHasGuided(true)],
            nextCount: 1,
            events: [.notificationPermission(.skipped(step: .onboarding))]
        ))
    }

    @Test("権限をリクエストしている間は、「あとで」を押しても受け付けない")
    func skipTapped_whileRequesting() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init(isNotificationGranted: false))
        let nextCount = TestBox(value: 0)
        let sut = makeSUT(fixture, nextCount: nextCount)
        sut.send(.enableTapped)

        // Act
        sut.send(.skipTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = NotificationGuideResult(fixture, sut: sut, nextCount: nextCount)
        #expect(actual == .init(
            state: .init(),
            calls: [.saveHasGuided(true), .requestAuthorization],
            nextCount: 1,
            events: [.notificationPermission(.permissionRequested(step: .onboarding, isGranted: false))]
        ))
    }

}

private extension OnboardingNotificationGuideViewModelTest {

    func makeSUT(
        _ fixture: OnboardingViewModelFixture,
        nextCount: TestBox<Int>
    ) -> OnboardingNotificationGuideViewModel {
        OnboardingNotificationGuideViewModel(
            notificationPermissionUseCase: fixture.dependencies.notificationPermissionUseCase,
            analyticsClient: fixture.auth.analyticsClient,
            tasks: fixture.tasks,
            onNext: { nextCount.value += 1 }
        )
    }

}

private struct NotificationGuideResult: Equatable {

    let state: OnboardingNotificationGuideViewModel.State
    let calls: [NotificationCall]
    let nextCount: Int
    let events: [AnalyticsEvent]

}

private extension NotificationGuideResult {

    @MainActor
    init(_ fixture: OnboardingViewModelFixture, sut: OnboardingNotificationGuideViewModel, nextCount: TestBox<Int>) {
        self.init(
            state: sut.state,
            calls: fixture.notificationCalls.value,
            nextCount: nextCount.value,
            events: fixture.events
        )
    }

}
