//
//  AppTabViewModelTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct AppTabViewModelTest {

    let pendingInvitationStore = PendingInvitationStore()
    let pendingRouteStore = PendingRouteStore()

    // MARK: - タブ

    @Test("タブを選ぶと、そのタブを出す")
    func tabSelected() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.tabSelected(.homework))

        // Assert

        #expect(viewModel.state == .init(selectedTab: .homework, cohabitantJoinToken: nil))
    }

    @Test("チュートリアルのステップが変わると、説明する画面のタブに切り替える", arguments: [
        (RegistrationTutorialStep.dashboard, TabType.dashboard),
        (.housework, .homework),
        (.houseworkComplete, .homework),
        (.thanks, .homework),
        (.bulkAction, .homework),
        (.houseworkTemplate, .homework),
    ])
    func tutorialStepChanged(step: RegistrationTutorialStep, expected: TabType) {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.tutorialStepChanged(from: nil, to: step))

        // Assert

        #expect(viewModel.state == .init(selectedTab: expected, cohabitantJoinToken: nil))
    }

    @Test("チュートリアルを終えると、ダッシュボードに戻す")
    func tutorialFinished() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.tutorialStepChanged(from: nil, to: .houseworkTemplate))

        // Act

        viewModel.send(.tutorialStepChanged(from: .houseworkTemplate, to: nil))

        // Assert

        #expect(viewModel.state == .init(selectedTab: .dashboard, cohabitantJoinToken: nil))
    }

    @Test("チュートリアルを出していなければ、選んでいるタブを変えない")
    func tutorialNotShown() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.tabSelected(.homework))

        // Act

        viewModel.send(.tutorialStepChanged(from: nil, to: nil))

        // Assert

        #expect(viewModel.state == .init(selectedTab: .homework, cohabitantJoinToken: nil))
    }

    // MARK: - 通知・App Intentから開く画面

    @Test("グループに参加していれば、開く画面を持つタブに切り替え、開く画面は残す", arguments: [
        (PendingRoute.houseworkDetail(houseworkId: "housework"), TabType.homework),
        (.houseworkComplete(houseworkTitle: "洗濯"), .homework),
        (.contributionAnalytics, .dashboard),
        (.thanksTargetList, .dashboard),
        (.inquiryDetail(inquiryId: "inquiry"), .dashboard),
        (.announcementList, .dashboard),
    ])
    func pendingRouteWithCohabitant(route: PendingRoute, expected: TabType) {
        // Arrange

        let viewModel = makeViewModel(selectedTab: expected == .dashboard ? .homework : .dashboard)
        pendingRouteStore.store(route)

        // Act

        viewModel.send(.pendingRouteChanged(hasCohabitant: true))

        // Assert

        #expect(viewModel.state == .init(selectedTab: expected, cohabitantJoinToken: nil))
        #expect(pendingRouteStore.pendingRoute == route)
    }

    @Test("グループに参加していなければ、家事・がんばりの画面は開かずに破棄し、タブも変えない", arguments: [
        PendingRoute.houseworkDetail(houseworkId: "housework"),
        .houseworkComplete(houseworkTitle: "洗濯"),
        .contributionAnalytics,
        .thanksTargetList,
    ])
    func pendingRouteWithoutCohabitant(route: PendingRoute) {
        // Arrange

        let viewModel = makeViewModel(selectedTab: .homework)
        pendingRouteStore.store(route)

        // Act

        viewModel.send(.pendingRouteChanged(hasCohabitant: false))

        // Assert

        #expect(viewModel.state == .init(selectedTab: .homework, cohabitantJoinToken: nil))
        #expect(pendingRouteStore.pendingRoute == nil)
    }

    @Test("問い合わせとお知らせは、グループに参加していなくてもダッシュボードから開く", arguments: [
        PendingRoute.inquiryDetail(inquiryId: "inquiry"),
        .announcementList,
    ])
    func pendingRouteWithoutCohabitantForAnyone(route: PendingRoute) {
        // Arrange

        let viewModel = makeViewModel(selectedTab: .homework)
        pendingRouteStore.store(route)

        // Act

        viewModel.send(.pendingRouteChanged(hasCohabitant: false))

        // Assert

        #expect(viewModel.state == .init(selectedTab: .dashboard, cohabitantJoinToken: nil))
        #expect(pendingRouteStore.pendingRoute == route)
    }

    // MARK: - 招待リンク

    @Test("招待リンクのトークンが届いていれば、参加画面に渡す")
    func cohabitantJoinToken() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        pendingInvitationStore.store("token")

        // Assert

        #expect(viewModel.state == .init(selectedTab: .dashboard, cohabitantJoinToken: "token"))
    }

    @Test("参加画面を閉じると、同じ招待で再び出さないようトークンを破棄する")
    func cohabitantJoinDismissed() {
        // Arrange

        let viewModel = makeViewModel()
        pendingInvitationStore.store("token")

        // Act

        viewModel.send(.cohabitantJoinDismissed)

        // Assert

        #expect(viewModel.state == .init(selectedTab: .dashboard, cohabitantJoinToken: nil))
    }

}

private extension AppTabViewModelTest {

    func makeViewModel(selectedTab: TabType = .dashboard) -> AppTabViewModel {
        let viewModel = AppTabViewModel(
            pendingInvitationStore: pendingInvitationStore,
            pendingRouteStore: pendingRouteStore
        )
        viewModel.send(.tabSelected(selectedTab))
        return viewModel
    }

}
