//
//  PaywallViewModelPurchaseTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

private typealias Fixture = PaywallViewModelFixture

/// Paywallの購入・復元
@MainActor
struct PaywallViewModelPurchaseTest {

    // MARK: 購入

    @Test("購入を押したら、選んでいるプランを購入する。途中は全画面の通信中の表示を出す")
    func purchaseTappedStartsPurchase() async {
        // Arrange

        let fixture = await Fixture.loaded()

        // Act

        fixture.viewModel.send(.purchaseTapped)

        // Assert

        let expected = PaywallViewModel.State(
            phase: Fixture.loadedPhase,
            selectedPackageId: "$rc_annual",
            isProcessing: true
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("購入が完了したら、お礼を出す")
    func purchaseCompleted() async {
        // Arrange

        let fixture = await Fixture.loaded(purchase: { _ in .purchased(paywallYearlyInfo) })

        // Act

        await fixture.sendAndWait(.purchaseTapped)

        // Assert

        let actual = Fixture.PurchaseCall(state: fixture.viewModel.state, packageIds: fixture.purchasedPackageIds.value)
        let expected = Fixture.PurchaseCall(
            state: .init(phase: .completed, selectedPackageId: "$rc_annual"),
            packageIds: ["$rc_annual"]
        )
        #expect(actual == expected)
    }

    @Test("購入をキャンセルしたら、プランの一覧を出したままにする")
    func purchaseCancelled() async {
        // Arrange

        let fixture = await Fixture.loaded(purchase: { _ in .cancelled })

        // Act

        await fixture.sendAndWait(.purchaseTapped)

        // Assert

        let expected = PaywallViewModel.State(phase: Fixture.loadedPhase, selectedPackageId: "$rc_annual")
        #expect(fixture.viewModel.state == expected)
    }

    @Test("購入が承認待ちになったら、承認待ちのアラートを出す")
    func purchasePending() async {
        // Arrange

        let fixture = await Fixture.loaded(purchase: { _ in .pending })

        // Act

        await fixture.sendAndWait(.purchaseTapped)

        // Assert

        let expected = PaywallViewModel.State(
            phase: Fixture.loadedPhase,
            selectedPackageId: "$rc_annual",
            alert: .purchasePending
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("購入に失敗したら、失敗のアラートを出し、エラーを記録する")
    func purchaseFails() async {
        // Arrange

        let fixture = await Fixture.loaded(purchase: { _ in throw DomainError.other })

        // Act

        await fixture.sendAndWait(.purchaseTapped)

        // Assert

        let actual = Fixture.PaywallResult(state: fixture.viewModel.state, reports: fixture.reports.value)
        let expected = Fixture.PaywallResult(
            state: .init(phase: Fixture.loadedPhase, selectedPackageId: "$rc_annual", alert: .purchaseFailed),
            reports: [.init(error: "other", context: ["operation": "purchase", "package_id": "$rc_annual"])]
        )
        #expect(actual == expected)
    }

    @Test("購入している途中にもう一度押しても、2度目は購入しない")
    func purchaseTappedWhileProcessing() async {
        // Arrange

        let fixture = await Fixture.loaded(purchase: { _ in .cancelled })
        fixture.viewModel.send(.purchaseTapped)

        // Act

        await fixture.sendAndWait(.purchaseTapped)

        // Assert

        #expect(fixture.purchasedPackageIds.value == ["$rc_annual"])
    }

    // MARK: 復元

    @Test("復元できたら、お礼を出す")
    func restoreSucceeded() async {
        // Arrange

        let fixture = await Fixture.loaded(restore: { paywallYearlyInfo })

        // Act

        await fixture.sendAndWait(.restoreTapped)

        // Assert

        let expected = PaywallViewModel.State(phase: .completed, selectedPackageId: "$rc_annual")
        #expect(fixture.viewModel.state == expected)
    }

    @Test("復元できる購入が無ければ、見つからなかったアラートを出す")
    func restoreNotFound() async {
        // Arrange

        let fixture = await Fixture.loaded(restore: { paywallFreeInfo })

        // Act

        await fixture.sendAndWait(.restoreTapped)

        // Assert

        let expected = PaywallViewModel.State(
            phase: Fixture.loadedPhase,
            selectedPackageId: "$rc_annual",
            alert: .restoreNotFound
        )
        #expect(fixture.viewModel.state == expected)
    }

    @Test("復元に失敗したら、失敗のアラートを出す")
    func restoreFails() async {
        // Arrange

        let fixture = await Fixture.loaded(restore: { throw DomainError.other })

        // Act

        await fixture.sendAndWait(.restoreTapped)

        // Assert

        let expected = PaywallViewModel.State(
            phase: Fixture.loadedPhase,
            selectedPackageId: "$rc_annual",
            alert: .restoreFailed
        )
        #expect(fixture.viewModel.state == expected)
    }

}
