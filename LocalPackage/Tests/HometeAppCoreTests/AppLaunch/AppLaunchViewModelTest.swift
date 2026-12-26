//
//  AppLaunchViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

@MainActor
struct AppLaunchViewModelTest {

    let tasks = TaskTracker()
    let auth = AccountAuthResult(id: "accountId")
    let account = Account(id: "accountId", userName: "userName", cohabitantId: nil)

    // MARK: - 出す画面

    @Test("利用を止めていなければ、起動の状態に合わせた画面を出す", arguments: LaunchCase.allCases)
    func screenWhenAvailable(launchCase: LaunchCase) {
        // Arrange

        let viewModel = makeViewModel(launchState: launchCase.launchState)

        // Act

        let screen = viewModel.screen

        // Assert

        #expect(screen == launchCase.expected)
    }

    @Test("利用を止めていれば、起動の状態に関係なく案内を出す。メンテナンスを優先する", arguments: [
        (true, false, true),
        (false, true, false),
        (true, true, true),
    ])
    func screenWhenUnavailable(isUnderMaintenance: Bool, isForceUpdateRequired: Bool, expectsMaintenance: Bool) {
        // Arrange

        let viewModel = makeViewModel(
            launchState: .notLoggedIn,
            isUnderMaintenance: isUnderMaintenance,
            isForceUpdateRequired: isForceUpdateRequired
        )

        // Act

        let screen = viewModel.screen

        // Assert

        #expect(screen == (expectsMaintenance ? .maintenance : .forceUpdate))
    }

    // MARK: - 変化の受け渡し

    @Test("サインインしてアカウントがあれば、反映を終えるとホームに入る")
    func authChangedToHome() async {
        // Arrange

        let viewModel = makeViewModel(fetchedAccount: account)

        // Act

        viewModel.send(.authChanged(.init(result: auth, alreadyLoadedAtInitiate: true)))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.screen == .home(.init(account: account)))
    }

    @Test("サインインしてアカウントが無ければ、反映を終えるとオンボーディングに入る")
    func authChangedToOnboarding() async {
        // Arrange

        let viewModel = makeViewModel(fetchedAccount: nil)

        // Act

        viewModel.send(.authChanged(.init(result: auth, alreadyLoadedAtInitiate: true)))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.screen == .onboarding(auth))
    }

    @Test("サインアウトすると、説明画面を出す")
    func authChangedToWelcome() async {
        // Arrange

        let viewModel = makeViewModel(launchState: .loggedIn(context: .init(account: account)))

        // Act

        viewModel.send(.authChanged(.init(result: nil, alreadyLoadedAtInitiate: true)))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.screen == .welcome)
    }

    @Test("アカウントを取得できなければ、説明画面に戻して失敗を伝える")
    func accountLoadFails() async {
        // Arrange

        let viewModel = makeViewModel(fetchFails: true)

        // Act

        viewModel.send(.authChanged(.init(result: auth, alreadyLoadedAtInitiate: true)))
        await tasks.waitUntilIdle()

        // Assert

        #expect((viewModel.screen, viewModel.accountLoadFailure) == (.welcome, .noNetwork))
    }

    @Test("説明画面が失敗を受け取ると、失敗を消す")
    func accountLoadFailureReceived() async {
        // Arrange

        let viewModel = makeViewModel(fetchFails: true)
        viewModel.send(.authChanged(.init(result: auth, alreadyLoadedAtInitiate: true)))
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.accountLoadFailureReceived)

        // Assert

        #expect(viewModel.accountLoadFailure == nil)
    }

    @Test("画面側から起動の状態を差し替えると、その画面を出す")
    func launchStateRequested() {
        // Arrange

        let viewModel = makeViewModel(launchState: .preLoggedIn(auth: auth))

        // Act

        viewModel.send(.launchStateRequested(.loggedIn(context: .init(account: account))))

        // Assert

        #expect(viewModel.screen == .home(.init(account: account)))
    }

}

extension AppLaunchViewModelTest {

    /// 起動の状態と、そのとき出す画面
    enum LaunchCase: CaseIterable {

        case launching
        case notLoggedIn
        case preLoggedIn
        case loggedIn
        case accountLinkRequired

        var launchState: LaunchState {
            switch self {
            case .launching: .launching
            case .notLoggedIn: .notLoggedIn
            case .preLoggedIn: .preLoggedIn(auth: Self.auth)
            case .loggedIn: .loggedIn(context: .init(account: Self.account))
            case .accountLinkRequired: .accountLinkRequired(context: Self.joinedContext)
            }
        }

        var expected: AppLaunchViewModel.Screen {
            switch self {
            case .launching: .launching
            case .notLoggedIn: .welcome
            case .preLoggedIn: .onboarding(Self.auth)
            case .loggedIn: .home(.init(account: Self.account))
            case .accountLinkRequired: .accountLink(Self.joinedContext)
            }
        }

        private static let auth = AccountAuthResult(id: "accountId")
        private static let account = Account(id: "accountId", userName: "userName", cohabitantId: nil)
        /// 匿名のままグループに参加している
        private static var joinedContext: LoginContext {
            .init(
                account: .init(id: "accountId", userName: "userName", cohabitantId: "cohabitantId"),
                isAnonymous: true
            )
        }

    }

}

private extension AppLaunchViewModelTest {

    func makeViewModel(
        launchState: LaunchState = .launching,
        fetchedAccount: Account? = nil,
        fetchFails: Bool = false,
        isUnderMaintenance: Bool = false,
        isForceUpdateRequired: Bool = false
    ) -> AppLaunchViewModel {
        let accountStore = AccountStore(accountInfoClient: .init(fetch: { _ in
            if fetchFails {
                throw DomainError.noNetwork
            }
            return fetchedAccount
        }))
        let launchStateStore = LaunchStateStore(
            accountStore: accountStore,
            authSubscriptionSyncUseCase: AuthSubscriptionSyncUseCase(
                accountStore: accountStore,
                cohabitantStore: CohabitantStore(),
                subscriptionStore: SubscriptionStore(),
                houseworkManager: .init(houseworkClient: .previewValue)
            ),
            launchState: launchState
        )
        return AppLaunchViewModel(
            launchStateStore: launchStateStore,
            forceUpdateStore: ForceUpdateStore(isForceUpdateRequired: isForceUpdateRequired),
            maintenanceStore: MaintenanceStore(isUnderMaintenance: isUnderMaintenance),
            tasks: tasks
        )
    }

}
