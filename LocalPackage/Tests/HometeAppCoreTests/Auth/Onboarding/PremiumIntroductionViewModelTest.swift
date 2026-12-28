//
//  PremiumIntroductionViewModelTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct PremiumIntroductionViewModelTest {

    @Test("画面を出したら、特典の説明を見たことを記録する")
    func appeared() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nextCount = TestBox(value: 0)
        let sut = PremiumIntroductionViewModel(analyticsClient: fixture.auth.analyticsClient) { nextCount.value += 1 }

        // Act
        sut.send(.appeared)

        // Assert
        let actual = PremiumIntroductionResult(state: sut.state, nextCount: nextCount.value, events: fixture.events)
        #expect(actual == .init(state: .init(), nextCount: 0, events: [.onboarding(.premiumIntroductionShown)]))
    }

    @Test("「プランを見る」を押したら、Paywallを出す")
    func showPaywallTapped() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nextCount = TestBox(value: 0)
        let sut = PremiumIntroductionViewModel(analyticsClient: fixture.auth.analyticsClient) { nextCount.value += 1 }

        // Act
        sut.send(.showPaywallTapped)

        // Assert
        let actual = PremiumIntroductionResult(state: sut.state, nextCount: nextCount.value, events: fixture.events)
        #expect(actual == .init(state: .init(isPresentingPaywall: true), nextCount: 0, events: []))
    }

    @Test("Paywallが閉じ始めただけでは、次へ進まない")
    func paywallClosed() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nextCount = TestBox(value: 0)
        let sut = PremiumIntroductionViewModel(analyticsClient: fixture.auth.analyticsClient) { nextCount.value += 1 }
        sut.send(.showPaywallTapped)

        // Act
        sut.send(.paywallClosed)

        // Assert
        let actual = PremiumIntroductionResult(state: sut.state, nextCount: nextCount.value, events: fixture.events)
        #expect(actual == .init(state: .init(), nextCount: 0, events: []))
    }

    @Test("Paywallが閉じ終わったら、購入したかに関わらず次へ進む")
    func paywallDismissed() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nextCount = TestBox(value: 0)
        let sut = PremiumIntroductionViewModel(analyticsClient: fixture.auth.analyticsClient) { nextCount.value += 1 }
        sut.send(.showPaywallTapped)

        // Act
        sut.send(.paywallDismissed)

        // Assert
        let actual = PremiumIntroductionResult(state: sut.state, nextCount: nextCount.value, events: fixture.events)
        #expect(actual == .init(state: .init(), nextCount: 1, events: []))
    }

    @Test("「あとで」を押したら、スキップしたことを記録して次へ進む")
    func skipTapped() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nextCount = TestBox(value: 0)
        let sut = PremiumIntroductionViewModel(analyticsClient: fixture.auth.analyticsClient) { nextCount.value += 1 }

        // Act
        sut.send(.skipTapped)

        // Assert
        let actual = PremiumIntroductionResult(state: sut.state, nextCount: nextCount.value, events: fixture.events)
        #expect(actual == .init(state: .init(), nextCount: 1, events: [.onboarding(.premiumIntroductionSkipped)]))
    }

    @Test("次へ進んだ後に押しても、もう一度は進まない")
    func skipTapped_afterNext() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nextCount = TestBox(value: 0)
        let sut = PremiumIntroductionViewModel(analyticsClient: fixture.auth.analyticsClient) { nextCount.value += 1 }
        sut.send(.skipTapped)

        // Act
        sut.send(.skipTapped)

        // Assert
        let actual = PremiumIntroductionResult(state: sut.state, nextCount: nextCount.value, events: fixture.events)
        #expect(actual == .init(
            state: .init(),
            nextCount: 1,
            events: [.onboarding(.premiumIntroductionSkipped), .onboarding(.premiumIntroductionSkipped)]
        ))
    }

}

private struct PremiumIntroductionResult: Equatable {

    let state: PremiumIntroductionViewModel.State
    let nextCount: Int
    let events: [AnalyticsEvent]

}
