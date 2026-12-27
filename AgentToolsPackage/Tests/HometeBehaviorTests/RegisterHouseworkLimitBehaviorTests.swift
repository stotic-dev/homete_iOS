//
//  RegisterHouseworkLimitBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 無料プランでいつもの家事が上限に達しているときの、家事の登録シート
@MainActor
@Suite(.supported(by: .registerFrequentLimit), .tearsDownScenarios)
struct RegisterHouseworkLimitBehaviorTests {

    @Test("無料プランでいつもの家事が上限に達していると、「いつもの家事に保存する」の代わりに上限の案内を出し、ペイウォールを閉じると入力に戻る")
    func frequentLimit() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.registerFrequentLimit)
        try await driver.performAndSettle("openRegister")
        try driver.perform("selectTab", ["tab": "manual"])
        try driver.perform("inputTitle", ["title": "皿洗い"])
        let manual = driver.snapshot
        try driver.perform("showFrequentLimit")
        try driver.perform("showPremium")

        // Act

        try driver.perform("closePaywall")

        // Assert

        var sheet = emptyManualSheet
        sheet.input.title = "皿洗い"
        sheet.pendingEntries = [.init(id: "editing", title: "皿洗い", point: 10)]
        sheet.canQueue = true
        sheet.canRegister = true
        let actual = LimitResult(manual: manual, afterPaywall: driver.snapshot)
        let expected = LimitResult(
            manual: AppSnapshot(
                currentScreen: .registerHousework,
                availableActions: [registerSelectTabAction()] + registerManualInputActions() + [
                    ActionDescriptor(name: "showFrequentLimit", summary: "「いつもの家事に保存する」を押す（無料プランの上限の案内を出す）"),
                    registerQueueAction,
                    registerSelectRequesteeAction,
                    registerShowPendingAction,
                    registerRegisterAction,
                    registerCancelAction,
                ],
                registerHouseworkHost: .init(),
                registerHousework: sheet
            ),
            afterPaywall: AppSnapshot(
                currentScreen: .registerHousework,
                availableActions: [registerSelectTabAction()] + registerManualInputActions() + [
                    ActionDescriptor(name: "showFrequentLimit", summary: "「いつもの家事に保存する」を押す（無料プランの上限の案内を出す）"),
                    registerQueueAction,
                    registerSelectRequesteeAction,
                    registerShowPendingAction,
                    registerRegisterAction,
                    registerCancelAction,
                ],
                registerHouseworkHost: .init(),
                registerHousework: sheet
            )
        )
        #expect(actual == expected)
    }

    @Test("上限の案内で「プレミアムプランを見る」を押すと、ペイウォールを出し、閉じるだけができる")
    func frequentLimitPaywall() async throws {
        // Arrange

        let driver = try await settledFrequentDriver(.registerFrequentLimit)
        try await driver.performAndSettle("openRegister")
        try driver.perform("selectTab", ["tab": "manual"])
        try driver.perform("showFrequentLimit")
        let alert = driver.snapshot

        // Act

        try driver.perform("showPremium")

        // Assert

        var alertSheet = emptyManualSheet
        alertSheet.presentation = "frequentLimitAlert"
        var paywallSheet = emptyManualSheet
        paywallSheet.presentation = "frequentLimitPaywall"
        let actual = PaywallResult(alert: alert, paywall: driver.snapshot)
        let expected = PaywallResult(
            alert: AppSnapshot(
                currentScreen: .registerHousework,
                availableActions: [
                    ActionDescriptor(name: "showPremium", summary: "上限の案内で「プレミアムプランを見る」を押す"),
                    ActionDescriptor(name: "closeAlert", summary: "上限の案内で「閉じる」を押す"),
                ],
                registerHouseworkHost: .init(),
                registerHousework: alertSheet
            ),
            paywall: AppSnapshot(
                currentScreen: .registerHousework,
                availableActions: [ActionDescriptor(name: "closePaywall", summary: "ペイウォールを閉じる")],
                registerHouseworkHost: .init(),
                registerHousework: paywallSheet
            )
        )
        #expect(actual == expected)
    }

}

private extension RegisterHouseworkLimitBehaviorTests {

    /// 「新しく入力」タブで、まだ何も入力していない登録シート
    var emptyManualSheet: RegisterHouseworkSnapshot {
        .init(
            selectedTab: "manual",
            frequentSections: [
                .init(category: .init(id: "uncategorized"), items: (1 ... 10).map { number in
                    .init(id: "item\(number)", title: "家事\(number)", point: 10)
                }),
            ],
            categories: registerCategories,
            input: .init(saveAsFrequentState: "limitReached"),
            requestCandidateIds: ["partner"]
        )
    }

    struct LimitResult: Equatable {

        let manual: AppSnapshot
        let afterPaywall: AppSnapshot

    }

    struct PaywallResult: Equatable {

        let alert: AppSnapshot
        let paywall: AppSnapshot

    }

}
