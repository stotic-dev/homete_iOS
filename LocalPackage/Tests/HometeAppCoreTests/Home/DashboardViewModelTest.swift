//
//  DashboardViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct DashboardViewModelTest {

    private let today = Date.previewDate(year: 2026, month: 1, day: 1)
    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    private let members = CohabitantMemberList(value: [.init(id: "own", userName: "たいち")], ownId: "own")
    private let tasks = TaskTracker()
    private let noTemplate = HouseworkTemplateContext(metadata: nil, houseworkTemplate: [])

    @Test("購読のどれかが初回の読み込みを終えていなければ、読み込み中にする")
    func loadStateChangedWhileLoading() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.loadStateChanged)

        // Assert

        #expect(viewModel.state == .init(isLoading: true))
    }

    @Test("購読のどれかが失敗していれば、読み込み中を解除してエラーを出す")
    func loadStateChangedWithFailure() async {
        // Arrange

        let cohabitantStore = await makeFailedCohabitantStore()
        let viewModel = makeViewModel(cohabitantStore: cohabitantStore)

        // Act

        viewModel.send(.loadStateChanged)

        // Assert

        #expect(viewModel.state == .init(loadFailure: .other, isLoading: false))
    }

    @Test("「再読み込み」を押すと、購読し直し終えるまで読み込み中にする")
    func retryTappedStartsLoading() async {
        // Arrange

        let cohabitantStore = await makeFailedCohabitantStore()
        let viewModel = makeViewModel(cohabitantStore: cohabitantStore)
        viewModel.send(.loadStateChanged)

        // Act

        viewModel.send(.retryTapped)

        // Assert

        #expect(viewModel.state == .init(loadFailure: .other, isLoading: true))
        await tasks.waitUntilIdle()
    }

    @Test("「再読み込み」で購読し直し、同じ失敗が続いていれば、読み込み中を解除してエラーを出したままにする")
    func retryFinishedWithSameFailure() async {
        // Arrange

        let resubscribeCount = TestBox(value: 0)
        let cohabitantStore = await makeFailedCohabitantStore()
        let viewModel = makeViewModel(
            cohabitantStore: cohabitantStore,
            resubscribe: { _ in resubscribeCount.value += 1 }
        )
        viewModel.send(.loadStateChanged)

        // Act

        viewModel.send(.retryTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(loadFailure: .other, isLoading: false))
        #expect(resubscribeCount.value == 1)
    }

    @Test("画面を出したままプランが変わってから「再読み込み」を押すと、押した時点のプランで購読し直す")
    func retryTappedResubscribesWithLatestContext() async {
        // Arrange

        let resubscribedContexts = TestBox<[DashboardViewModel.Context]>(value: [])
        let cohabitantStore = await makeFailedCohabitantStore()
        let viewModel = makeViewModel(
            cohabitantStore: cohabitantStore,
            isPremium: true,
            resubscribe: { resubscribedContexts.value.append($0) }
        )
        let freeContext = DashboardViewModel.Context(
            now: today,
            template: nil,
            hasTemplate: false,
            members: members,
            account: account,
            isPremium: false,
            isAdsEnabled: true,
            templateContext: noTemplate
        )
        viewModel.send(.contextChanged(freeContext))
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.retryTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(resubscribedContexts.value == [freeContext])
    }

    @Test("広告の「広告を消す」を押すと、ペイウォールを出し、押したことを送る")
    func removeAdsPromotionTappedPresentsPaywall() {
        // Arrange

        let events = TestBox<[AnalyticsEvent]>(value: [])
        let viewModel = makeViewModel(analyticsClient: .init(log: { events.value.append($0) }))

        // Act

        viewModel.send(.removeAdsPromotionTapped)

        // Assert

        #expect(viewModel.state == .init(isShowingPaywall: true))
        #expect(events.value == [.advertisement(step: .dashboard)])
    }

    @Test("ペイウォールを閉じると、出していない状態に戻す")
    func paywallDismissedHidesPaywall() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.removeAdsPromotionTapped)

        // Act

        viewModel.send(.paywallDismissed)

        // Assert

        #expect(viewModel.state == .init())
    }

    @Test("家事テンプレートを勧めるバナーを押すと、家事テンプレートの画面を出す")
    func templateBannerTappedPresentsHouseworkTemplate() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.templateBannerTapped)

        // Assert

        #expect(viewModel.state == .init(isShowingHouseworkTemplate: true))
    }

    @Test("家事テンプレートの画面を閉じると、出していない状態に戻す")
    func houseworkTemplateDismissedHidesHouseworkTemplate() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.templateBannerTapped)

        // Act

        viewModel.send(.houseworkTemplateDismissed)

        // Assert

        #expect(viewModel.state == .init())
    }

    @Test("画面の外から決まる値が変わると、今日の家事・貢献度のサマリー・やり残している家事にも渡す")
    func contextChangedForwardsToChildren() async {
        // Arrange

        let viewModel = makeViewModel()
        let tomorrow = Date.previewDate(year: 2026, month: 1, day: 2)
        let context = DashboardViewModel.Context(
            now: tomorrow,
            template: nil,
            hasTemplate: true,
            members: members,
            account: account,
            isPremium: true,
            isAdsEnabled: false,
            templateContext: noTemplate
        )

        // Act

        viewModel.send(.contextChanged(context))

        // Assert

        #expect(viewModel.context == context)
        #expect(viewModel.today.context == .init(now: tomorrow, template: nil, members: members, account: account))
        #expect(viewModel.contributionSummary.context == .init(
            now: tomorrow,
            members: members,
            account: account,
            isPremium: true,
            isAdsEnabled: false
        ))
        #expect(viewModel.pastIncomplete.context == .init(
            now: tomorrow,
            members: members,
            account: account,
            storagePolicy: .premium
        ))
        await tasks.waitUntilIdle()
    }

    @Test(
        "広告は、広告が有効でプレミアムでないときだけ出す",
        arguments: [
            (isPremium: false, isAdsEnabled: true, expected: true),
            (isPremium: true, isAdsEnabled: true, expected: false),
            (isPremium: false, isAdsEnabled: false, expected: false),
        ]
    )
    func showsAdvertisement(isPremium: Bool, isAdsEnabled: Bool, expected: Bool) {
        // Arrange

        let viewModel = makeViewModel(isPremium: isPremium, isAdsEnabled: isAdsEnabled)

        // Act

        let actual = viewModel.showsAdvertisement

        // Assert

        #expect(actual == expected)
    }

    @Test("家事テンプレートを勧めるバナーは、テンプレートが1件も無いときだけ出す", arguments: [(false, true), (true, false)])
    func showsTemplateBanner(hasTemplate: Bool, expected: Bool) {
        // Arrange

        let viewModel = makeViewModel(hasTemplate: hasTemplate)

        // Act

        let actual = viewModel.showsTemplateBanner

        // Assert

        #expect(actual == expected)
    }

}

private extension DashboardViewModelTest {

    func makeViewModel(
        cohabitantStore: CohabitantStore = CohabitantStore(),
        analyticsClient: AnalyticsClient = .init(),
        hasTemplate: Bool = false,
        isPremium: Bool = false,
        isAdsEnabled: Bool = true,
        resubscribe: @escaping @MainActor (DashboardViewModel.Context) async -> Void = { _ in }
    ) -> DashboardViewModel {
        DashboardViewModel(
            context: .init(
                now: today,
                template: nil,
                hasTemplate: hasTemplate,
                members: members,
                account: account,
                isPremium: isPremium,
                isAdsEnabled: isAdsEnabled,
                templateContext: noTemplate
            ),
            houseworkListStore: HouseworkListStore(),
            contributionStore: .makeForTest(items: [], fetchedRange: today ... today, calendar: .japanese),
            cohabitantStore: cohabitantStore,
            encouragementCommentStore: .init(comment: nil),
            encouragementDisplayRecordClient: .previewValue,
            analyticsClient: analyticsClient,
            intentDonationClient: .init(),
            calendar: .japanese,
            tasks: tasks,
            resubscribe: resubscribe
        )
    }

    /// グループの購読に失敗した状態の`CohabitantStore`を作る
    func makeFailedCohabitantStore() async -> CohabitantStore {
        let store = CohabitantStore(cohabitantClient: .init(addSnapshotListener: { _, _ in
            AsyncThrowingStream { $0.finish(throwing: DomainError.other) }
        }))
        await store.addSnapshotListenerIfNeeded("cohabitant", ownId: "own")
        while store.loadState == .loading {
            await Task.yield()
        }
        return store
    }

}
