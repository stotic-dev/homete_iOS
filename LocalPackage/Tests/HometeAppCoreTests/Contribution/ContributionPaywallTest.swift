//
//  ContributionPaywallTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

/// 貢献度の分析画面（`ContributionAnalyticsViewModel`）のペイウォール・広告
@MainActor
struct ContributionPaywallTest {

    private let calendar = Calendar.japanese
    private let now = Date.previewDate(year: 2026, month: 1, day: 15, hour: 12)

    @Test("保存期間を超えたときの案内からプレミアムプランへ進むと、その導線でペイウォールを出す")
    func upgradeTappedPresentsPaywall() {
        // Arrange

        let store = makeStore()
        let viewModel = makeViewModel(store: store)

        // Act

        viewModel.send(.upgradeTapped)

        // Assert

        let expected = ContributionAnalyticsViewModel.State(
            selectedPeriod: .init(type: .month, anchor: now),
            isPresentedPaywall: true,
            paywallStep: .contributionStorageLimit
        )
        #expect(viewModel.state == expected)
    }

    @Test("ペイウォールを閉じると表示をやめ、出したときの導線は残す")
    func paywallDismissedKeepsStep() {
        // Arrange

        let store = makeStore()
        let viewModel = makeViewModel(store: store)
        viewModel.send(.upgradeTapped)

        // Act

        viewModel.send(.paywallDismissed)

        // Assert

        let expected = ContributionAnalyticsViewModel.State(
            selectedPeriod: .init(type: .month, anchor: now),
            isPresentedPaywall: false,
            paywallStep: .contributionStorageLimit
        )
        #expect(viewModel.state == expected)
    }

    @Test("広告の「広告を非表示にする」を押すと、イベントを送って広告の導線でペイウォールを出す")
    func removeAdsTappedLogsAndPresentsPaywall() {
        // Arrange

        let events = TestBox<[AnalyticsEvent]>(value: [])
        let store = makeStore()
        let viewModel = makeViewModel(store: store, analyticsClient: .init(log: { events.value.append($0) }))

        // Act

        viewModel.send(.removeAdsTapped)

        // Assert

        #expect(viewModel.state == .init(
            selectedPeriod: .init(type: .month, anchor: now),
            isPresentedPaywall: true,
            paywallStep: .boardAd
        ))
        #expect(events.value == [.advertisement(step: .contributionAnalytics)])
    }

    @Test("広告は無料プランで広告が有効なときだけ出し、プレミアムプランになったら出さない")
    func isShowAdFollowsContext() {
        // Arrange

        let store = makeStore()
        let viewModel = makeViewModel(store: store)
        let wasShowingAd = viewModel.isShowAd

        // Act

        viewModel.send(.contextChanged(makeContext(isPremium: true)))

        // Assert

        #expect(wasShowingAd)
        #expect(!viewModel.isShowAd)
    }

}

private extension ContributionPaywallTest {

    func makeContext(isPremium: Bool = false) -> ContributionAnalyticsViewModel.Context {
        .init(
            now: now,
            members: .init(value: [.init(id: "own", userName: "たいち")], ownId: "own"),
            account: .init(id: "own", userName: "たいち", cohabitantId: "cohabitant"),
            isPremium: isPremium,
            isAdsEnabled: true
        )
    }

    func makeStore() -> ContributionStore {
        .makeForTest(
            items: [],
            fetchedRange: Date.previewDate(year: 2026, month: 1, day: 1) ... now,
            calendar: calendar
        )
    }

    func makeViewModel(
        store: ContributionStore,
        analyticsClient: AnalyticsClient = .init()
    ) -> ContributionAnalyticsViewModel {
        ContributionAnalyticsViewModel(
            context: makeContext(),
            contributionStore: store,
            analyticsClient: analyticsClient,
            calendar: calendar,
            tasks: TaskTracker()
        )
    }

}
