//
//  SettingViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

@MainActor
struct SettingViewModelTest {

    let tasks = TaskTracker()
    let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    let invitation = CohabitantInvitation(
        token: "token",
        cohabitantId: "cohabitant",
        expiresAt: .previewDate(year: 2026, month: 1, day: 8)
    )
    let pendingRouteStore = PendingRouteStore()
    let events = TestBox<[AnalyticsEvent]>(value: [])
    let openedPages = TestBox<[SettingExternalPage]>(value: [])

    // MARK: - メニュー

    @Test(
        "pushで開く項目を押すと、その画面を積む",
        arguments: [
            (SettingMenuItem.notificationPermission, SettingDestination.notification),
            (.inquiry, .inquiryList),
            (.license, .licenseList),
        ]
    )
    func menuItemPushes(item: SettingMenuItem, expected: SettingDestination) {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.menuItemTapped(item))

        // Assert

        #expect(viewModel.state == .init(path: [expected]))
    }

    @Test(
        "家事テンプレート・いつもの家事を押すと、全画面で出す",
        arguments: [
            (SettingMenuItem.taskTemplate, SettingViewModel.FullScreen.houseworkTemplate),
            (.frequentHousework, .frequentHousework),
        ]
    )
    func menuItemPresentsFullScreen(item: SettingMenuItem, expected: SettingViewModel.FullScreen) {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.menuItemTapped(item))

        // Assert

        #expect(viewModel.state == .init(fullScreen: expected))
    }

    @Test("無料プランで「プレミアムプラン」を押すと、ペイウォールを出す")
    func premiumPlanOnFree() {
        // Arrange

        let viewModel = makeViewModel(plan: .free)

        // Act

        viewModel.send(.menuItemTapped(.premiumPlan))

        // Assert

        #expect(viewModel.state == .init(fullScreen: .paywall))
    }

    @Test("契約中に「プレミアムプラン」を押すと、サブスクリプション管理を開く")
    func premiumPlanOnSubscription() {
        // Arrange

        let viewModel = makeViewModel(plan: .subscription(period: .monthly, nextRenewalDate: nil, willRenew: true))

        // Act

        viewModel.send(.menuItemTapped(.premiumPlan))

        // Assert

        #expect(viewModel.state == .init(path: [.subscriptionManagement]))
    }

    @Test(
        "利用規約・プライバシーポリシーを押すと、外部のブラウザで開き、画面は変えない",
        arguments: [
            (SettingMenuItem.termsOfService, SettingExternalPage.termsOfService),
            (.privacyPolicy, .privacyPolicy),
        ]
    )
    func externalPage(item: SettingMenuItem, expected: SettingExternalPage) {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.menuItemTapped(item))

        // Assert

        #expect(openedPages.value == [expected])
        #expect(viewModel.state == .init())
    }

    @Test("ライセンスの一覧で項目を押すと、その詳細を積む")
    func licenseTapped() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.menuItemTapped(.license))

        // Act

        viewModel.send(.licenseTapped(id: "prefire"))

        // Assert

        #expect(viewModel.state == .init(path: [.licenseList, .licenseDetail(licenseId: "prefire")]))
    }

    @Test("通知から問い合わせの詳細を開くと、問い合わせの一覧と詳細だけを積む")
    func pendingInquiryDetail() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.menuItemTapped(.license))
        pendingRouteStore.store(.inquiryDetail(inquiryId: "inquiry-1"))

        // Act

        viewModel.send(.pendingRouteChanged)

        // Assert

        #expect(viewModel.state == .init(path: [.inquiryList, .inquiryDetail(inquiryId: "inquiry-1")]))
        #expect(pendingRouteStore.pendingRoute == nil)
    }

    // MARK: - 招待

    @Test("「メンバーを招待」を押すと、招待リンクを発行して共有シートを出す")
    func invitationIssued() async {
        // Arrange

        let viewModel = makeViewModel(issue: { [invitation] in invitation })

        // Act

        viewModel.send(.menuItemTapped(.memberInvitation))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(sharingInvitation: invitation))
        #expect(events.value == [.cohabitantInvitation(.issued(screen: .setting, isSuccess: true))])
    }

    @Test("招待リンクを発行できなければ、エラーを出す")
    func invitationFails() async {
        // Arrange

        let viewModel = makeViewModel(issue: { throw DomainError.noNetwork })

        // Act

        viewModel.send(.menuItemTapped(.memberInvitation))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(error: .noNetwork))
        #expect(events.value == [.cohabitantInvitation(.issued(screen: .setting, isSuccess: false))])
    }

    @Test("匿名のまま招待を共有し終えると、送った招待を残し、Apple連携のシートを出す")
    func sharedAsAnonymous() async {
        // Arrange

        let saved = TestBox<[SentCohabitantInvitation]>(value: [])
        let viewModel = makeViewModel(
            isAnonymous: true,
            issue: { [invitation] in invitation },
            saveSentInvitation: { saved.value.append($0) }
        )
        viewModel.send(.menuItemTapped(.memberInvitation))
        await tasks.waitUntilIdle()
        viewModel.send(.shareDismissed)

        // Act

        viewModel.send(.shareFinished(invitation, isCompleted: true))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(isPresentedAccountLink: true))
        #expect(saved.value == [.init(accountId: "own", token: "token", expiresAt: invitation.expiresAt)])
    }

    @Test("共有をやめたら、送った招待は残さない")
    func shareCancelled() async {
        // Arrange

        let saved = TestBox<[SentCohabitantInvitation]>(value: [])
        let viewModel = makeViewModel(
            isAnonymous: true,
            issue: { [invitation] in invitation },
            saveSentInvitation: { saved.value.append($0) }
        )
        viewModel.send(.menuItemTapped(.memberInvitation))
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.shareFinished(invitation, isCompleted: false))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init())
        #expect(saved.value.isEmpty)
    }

    // MARK: - ログアウト・退会

    @Test("ログアウトの確認で「ログアウト」を押すと、確認を閉じてサインアウトする")
    func logoutConfirmed() async {
        // Arrange

        let signOutCount = TestBox(value: 0)
        let viewModel = makeViewModel(accountAuthClient: .init(signOut: { signOutCount.value += 1 }))
        viewModel.send(.logoutTapped)

        // Act

        viewModel.send(.logoutConfirmed)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init())
        #expect(signOutCount.value == 1)
    }

    @Test("退会の確認で「解約手続きへ」を押すと、確認を閉じてサブスクリプション管理を開く")
    func manageSubscriptionInDeletion() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.accountDeletionTapped)

        // Act

        viewModel.send(.manageSubscriptionInDeletionTapped)

        // Assert

        #expect(viewModel.state == .init(path: [.subscriptionManagement]))
    }

    @Test(
        "ログアウト・退会の行を押すと、確認のアラートを出す",
        arguments: [
            (SettingViewModel.Action.logoutTapped, SettingViewModel.Alert.logoutConfirm),
            (.accountDeletionTapped, .accountDeletionConfirm),
        ]
    )
    func alertPresented(action: SettingViewModel.Action, expected: SettingViewModel.Alert) {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(action)

        // Assert

        #expect(viewModel.state == .init(alert: expected))
    }

    @Test("確認のアラートで「キャンセル」を押すと、アラートを閉じる")
    func alertDismissed() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.accountDeletionTapped)

        // Act

        viewModel.send(.alertDismissed)

        // Assert

        #expect(viewModel.state == .init())
    }

    // MARK: - メニューの項目

    @Test("グループに参加していなければ、招待・家事テンプレート・いつもの家事を並べない")
    func menuGroupsWithoutGroup() {
        // Arrange

        let viewModel = makeViewModel(account: .init(id: "own", userName: "たいち", cohabitantId: nil))

        // Act

        let actual = viewModel.menuGroups.flatMap(\.items)

        // Assert

        #if DEBUG
        let expected: [SettingMenuItem] = [
            .notificationPermission, .premiumPlan, .inquiry, .termsOfService, .privacyPolicy, .license, .debugMenu,
        ]
        #else
        let expected: [SettingMenuItem] = [
            .notificationPermission, .premiumPlan, .inquiry, .termsOfService, .privacyPolicy, .license,
        ]
        #endif
        #expect(actual == expected)
    }

}

private extension SettingViewModelTest {

    func makeViewModel(
        account: Account? = nil,
        isAnonymous: Bool = false,
        plan: SubscriptionPlan = .free,
        issue: (@Sendable () async throws -> CohabitantInvitation)? = nil,
        saveSentInvitation: (@Sendable (SentCohabitantInvitation) async -> Void)? = nil,
        accountAuthClient: AccountAuthClient = .previewValue
    ) -> SettingViewModel {
        let events = events
        let openedPages = openedPages
        let analyticsClient = AnalyticsClient(log: { events.value.append($0) })
        return SettingViewModel(
            context: .init(
                account: account ?? self.account,
                isAnonymous: isAnonymous,
                plan: plan,
                isInvitationLinkAvailable: true
            ),
            inquiryListStore: InquiryListStore(),
            cohabitantStore: CohabitantStore(),
            sentInvitationStore: SentInvitationStore(sentInvitationClient: .init(save: saveSentInvitation)),
            accountAuthStore: AccountAuthStore(accountAuthClient: accountAuthClient),
            pendingRouteStore: pendingRouteStore,
            dependencies: .init(
                cohabitantInvitationClient: .init(issue: issue ?? { CohabitantInvitation.preview }),
                analyticsClient: analyticsClient,
                thanksLiveActivityUseCase: AppDependencies.previewValue.thanksLiveActivityUseCase,
                makeProfileSetting: { fatalError("このテストではプロフィール設定を開かない") },
                openExternalPage: { openedPages.value.append($0) },
                now: { .previewDate(year: 2026, month: 1, day: 1) }
            ),
            tasks: tasks
        )
    }

}
