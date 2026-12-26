//
//  PaywallViewModelTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

private typealias Fixture = PaywallViewModelFixture

@MainActor
struct PaywallViewModelTest {

    // MARK: プランの取得

    @Test("画面を出したら、プランの一覧を取得し、年額を先頭に並べて年額を選ぶ")
    func appearedLoadsYearlyFirst() async {
        // Arrange

        let fixture = Fixture(offering: { .init(packages: [paywallMonthly, paywallYearly]) })

        // Act

        await fixture.sendAndWait(.appeared)

        // Assert

        let expected = PaywallViewModel.State(
            phase: .loaded(.init(packages: [paywallYearly, paywallMonthly])),
            selectedPackageId: "$rc_annual"
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("年額を契約中なら、契約中でない月額を選ぶ")
    func appearedSkipsSubscribedPackage() async {
        // Arrange

        let fixture = Fixture(
            offering: { .init(packages: [paywallMonthly, paywallYearly]) },
            entitlementInfo: paywallYearlyInfo
        )

        // Act

        await fixture.sendAndWait(.appeared)

        // Assert

        let expected = PaywallViewModel.State(
            phase: .loaded(.init(packages: [paywallYearly, paywallMonthly])),
            selectedPackageId: "$rc_monthly"
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("取得している途中は、取得中を出す")
    func appearedShowsLoading() {
        // Arrange

        let fixture = Fixture(offering: { .init(packages: [paywallYearly]) })

        // Act

        fixture.viewModel.send(.appeared)

        // Assert

        #expect(fixture.viewModel.state == PaywallViewModel.State(phase: .loading))
    }

    @Test("プランの一覧を取得できなかったら、取得の失敗を出し、エラーを記録する")
    func appearedFails() async {
        // Arrange

        let fixture = Fixture(offering: { throw DomainError.noNetwork })

        // Act

        await fixture.sendAndWait(.appeared)

        // Assert

        let actual = Fixture.PaywallResult(state: fixture.viewModel.state, reports: fixture.reports.value)
        let expected = Fixture.PaywallResult(
            state: .init(phase: .loadFailed),
            reports: [.init(error: "noNetwork", context: ["operation": "fetch_offering"])]
        )
        #expect(actual == expected)
    }

    @Test("プランが1つも無ければ、取得の失敗を出し、エラーを記録する")
    func appearedWithEmptyOffering() async {
        // Arrange

        let fixture = Fixture(offering: { .init(packages: []) })

        // Act

        await fixture.sendAndWait(.appeared)

        // Assert

        let actual = Fixture.PaywallResult(state: fixture.viewModel.state, reports: fixture.reports.value)
        let expected = Fixture.PaywallResult(
            state: .init(phase: .loadFailed),
            reports: [.init(error: "offeringNotFound", context: ["operation": "fetch_offering"])]
        )
        #expect(actual == expected)
    }

    @Test("取得の失敗から「もう一度試す」を押したら、取得し直す")
    func retryTapped() async {
        // Arrange

        let attempts = TestBox(value: 0)
        let fixture = Fixture(offering: {
            attempts.value += 1
            guard attempts.value > 1 else { throw DomainError.noNetwork }
            return .init(packages: [paywallYearly])
        })
        await fixture.sendAndWait(.appeared)

        // Act

        await fixture.sendAndWait(.retryTapped)

        // Assert

        let expected = PaywallViewModel.State(
            phase: .loaded(.init(packages: [paywallYearly])),
            selectedPackageId: "$rc_annual"
        )
        #expect(fixture.viewModel.state == expected)
    }

    // MARK: プランを選ぶ

    @Test("プランを押したら、そのプランを選ぶ")
    func packageSelected() async {
        // Arrange

        let fixture = await Fixture.loaded()

        // Act

        fixture.viewModel.send(.packageSelected("$rc_monthly"))

        // Assert

        let expected = PaywallViewModel.State(phase: Fixture.loadedPhase, selectedPackageId: "$rc_monthly")
        #expect(fixture.viewModel.state == expected)
    }

    // MARK: アラート・閉じる

    @Test("アラートを閉じたら、アラートを消す")
    func alertDismissed() async {
        // Arrange

        let fixture = await Fixture.loaded(restore: { paywallFreeInfo })
        await fixture.sendAndWait(.restoreTapped)

        // Act

        fixture.viewModel.send(.alertDismissed)

        // Assert

        let expected = PaywallViewModel.State(phase: Fixture.loadedPhase, selectedPackageId: "$rc_annual")
        #expect(fixture.viewModel.state == expected)
    }

    @Test("閉じるボタンを押したら、閉じたことを返す")
    func closeTapped() async {
        // Arrange

        let fixture = await Fixture.loaded()

        // Act

        fixture.viewModel.send(.closeTapped)

        // Assert

        let actual = Fixture.CloseResult(isClosed: fixture.viewModel.isClosed, finishCount: fixture.finishCount.value)
        #expect(actual == Fixture.CloseResult(isClosed: true, finishCount: 1))
    }

    @Test("閉じた後にもう一度閉じるボタンを押しても、閉じたことを2度は返さない")
    func closeTappedTwice() async {
        // Arrange

        let fixture = await Fixture.loaded()
        fixture.viewModel.send(.closeTapped)

        // Act

        fixture.viewModel.send(.closeTapped)

        // Assert

        let actual = Fixture.CloseResult(isClosed: fixture.viewModel.isClosed, finishCount: fixture.finishCount.value)
        #expect(actual == Fixture.CloseResult(isClosed: true, finishCount: 1))
    }

    @Test("購入している途中に親が閉じたら、購入の結果を反映しない")
    func closeWhileProcessing() async {
        // Arrange

        let fixture = await Fixture.loaded(purchase: { _ in .purchased(paywallYearlyInfo) })
        fixture.viewModel.send(.purchaseTapped)

        // Act

        fixture.viewModel.close()

        // Assert

        await fixture.tasks.waitUntilIdle()
        let expected = PaywallViewModel.State(
            phase: Fixture.loadedPhase,
            selectedPackageId: "$rc_annual",
            isProcessing: true
        )
        #expect(fixture.viewModel.state == expected)
    }

}
