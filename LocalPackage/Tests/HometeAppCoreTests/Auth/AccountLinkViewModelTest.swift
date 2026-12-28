//
//  AccountLinkViewModelTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct AccountLinkViewModelTest {

    private static let link = AuthCall.linkWithApple(tokenId: "testTokenId", nonce: "testNonce")

    // MARK: 連携

    @Test("Appleでサインインできたら、連携して完了を伝える")
    func signInWithApple_success() async {
        // Arrange
        let sut = AccountLinkFixture(failing: [:])

        // Act
        sut.viewModel.send(.signInWithAppleFinished(.success(authSignInResult)))
        await sut.auth.tasks.waitUntilIdle()

        // Assert
        #expect(sut.result == .init(
            state: .init(),
            calls: [Self.link],
            events: [.accountLink(.init(entry: .onboarding, result: .success))],
            completedCount: 1
        ))
    }

    @Test("Appleアカウントがすでに使われていたら、そのアカウントへ切り替えるかを確認する")
    func signInWithApple_credentialAlreadyInUse() async {
        // Arrange
        let sut = AccountLinkFixture(
            failing: [Self.link: AccountLinkError.credentialAlreadyInUse(authExistingCredential)]
        )

        // Act
        sut.viewModel.send(.signInWithAppleFinished(.success(authSignInResult)))
        await sut.auth.tasks.waitUntilIdle()

        // Assert
        #expect(sut.result == .init(
            state: .init(isPresentingExistingAccountAlert: true),
            calls: [Self.link]
        ))
    }

    @Test("連携に失敗したら、エラーを出す")
    func signInWithApple_linkFails() async {
        // Arrange
        let sut = AccountLinkFixture(failing: [Self.link: DomainError.noNetwork])

        // Act
        sut.viewModel.send(.signInWithAppleFinished(.success(authSignInResult)))
        await sut.auth.tasks.waitUntilIdle()

        // Assert
        #expect(sut.result == .init(
            state: .init(error: .noNetwork),
            calls: [Self.link],
            events: [.accountLink(.init(entry: .onboarding, result: .failure))]
        ))
    }

    @Test("Appleのシートを自分で閉じたら、何も送らずに画面に留まる")
    func signInWithApple_canceled() {
        // Arrange
        let sut = AccountLinkFixture(failing: [:])

        // Act
        sut.viewModel.send(.signInWithAppleFinished(.failure(.canceled)))

        // Assert
        #expect(sut.result == .init(state: .init()))
    }

    @Test("Appleのシートで失敗したら、認証のエラーを出す")
    func signInWithApple_failed() {
        // Arrange
        let sut = AccountLinkFixture(failing: [:])

        // Act
        sut.viewModel.send(.signInWithAppleFinished(.failure(.failed(.invalidCredential))))

        // Assert
        #expect(sut.result == .init(
            state: .init(error: .failAuth),
            events: [.accountLink(.init(entry: .onboarding, result: .failure))]
        ))
    }

    // MARK: 既存のアカウントへの切り替え

    @Test("確認で「ログインする」を押したら、匿名のアカウントを消して既存のアカウントへ切り替え、完了を伝える")
    func switchToExistingAccountTapped_success() async {
        // Arrange
        let sut = await AccountLinkFixture.presentingExistingAccountAlert(failing: [:])

        // Act
        sut.viewModel.send(.switchToExistingAccountTapped)
        await sut.auth.tasks.waitUntilIdle()

        // Assert
        #expect(sut.result == .init(
            state: .init(),
            calls: [Self.link, .deleteAnonymousAccount, .signInWithExistingCredential],
            events: [.login(isSuccess: true), .accountLink(.init(entry: .onboarding, result: .conflictSwitched))],
            completedCount: 1
        ))
    }

    @Test("既存のアカウントへの切り替えに失敗したら、エラーを出す")
    func switchToExistingAccountTapped_failure() async {
        // Arrange
        let sut = await AccountLinkFixture.presentingExistingAccountAlert(
            failing: [.signInWithExistingCredential: DomainError.noNetwork]
        )

        // Act
        sut.viewModel.send(.switchToExistingAccountTapped)
        await sut.auth.tasks.waitUntilIdle()

        // Assert
        #expect(sut.result == .init(
            state: .init(error: .noNetwork),
            calls: [Self.link, .deleteAnonymousAccount, .signInWithExistingCredential],
            events: [.login(isSuccess: false), .accountLink(.init(entry: .onboarding, result: .failure))]
        ))
    }

    @Test("確認が閉じた後に「ログインする」が届いても、既存のアカウントへ切り替える")
    func switchToExistingAccountTapped_afterAlertDismissed() async {
        // Arrange
        let sut = await AccountLinkFixture.presentingExistingAccountAlert(failing: [:])
        sut.viewModel.send(.existingAccountAlertDismissed)

        // Act
        sut.viewModel.send(.switchToExistingAccountTapped)
        await sut.auth.tasks.waitUntilIdle()

        // Assert
        #expect(sut.result == .init(
            state: .init(),
            calls: [Self.link, .deleteAnonymousAccount, .signInWithExistingCredential],
            events: [.login(isSuccess: true), .accountLink(.init(entry: .onboarding, result: .conflictSwitched))],
            completedCount: 1
        ))
    }

    @Test("確認で「キャンセル」を押したら、切り替えずに確認を閉じる")
    func cancelSwitchingTapped() async {
        // Arrange
        let sut = await AccountLinkFixture.presentingExistingAccountAlert(failing: [:])

        // Act
        sut.viewModel.send(.cancelSwitchingTapped)

        // Assert
        #expect(sut.result == .init(
            state: .init(),
            calls: [Self.link],
            events: [.accountLink(.init(entry: .onboarding, result: .cancel))]
        ))
    }

    // MARK: 閉じる

    @Test("閉じるボタンを押したら、閉じたことを伝えて、以降の操作を受け付けない")
    func closeTapped() {
        // Arrange
        let sut = AccountLinkFixture(failing: [:], isClosable: true)

        // Act
        sut.viewModel.send(.closeTapped)

        // Assert
        #expect(sut.result == .init(
            state: .init(),
            events: [.accountLink(.init(entry: .onboarding, result: .cancel))],
            closedCount: 1,
            isClosed: true
        ))
    }

    @Test("閉じられない画面では、閉じる操作が届いても閉じない")
    func closeTapped_notClosable() {
        // Arrange
        let sut = AccountLinkFixture(failing: [:])

        // Act
        sut.viewModel.send(.closeTapped)

        // Assert
        #expect(sut.result == .init(state: .init()))
    }

    @Test("エラーを閉じたら、エラーを消す")
    func errorDismissed() {
        // Arrange
        let sut = AccountLinkFixture(failing: [:])
        sut.viewModel.send(.signInWithAppleFinished(.failure(.failed(.invalidCredential))))

        // Act
        sut.viewModel.send(.errorDismissed)

        // Assert
        #expect(sut.result == .init(
            state: .init(),
            events: [.accountLink(.init(entry: .onboarding, result: .failure))]
        ))
    }

}

/// アカウント連携のViewModelと、閉じた・完了したことの記録
@MainActor
private struct AccountLinkFixture {

    struct Result: Equatable {

        var state: AccountLinkViewModel.State
        var calls: [AuthCall] = []
        var events: [AnalyticsEvent] = []
        var completedCount = 0
        var closedCount = 0
        var isClosed = false

    }

    let auth: AuthViewModelFixture
    let viewModel: AccountLinkViewModel
    let completedCount: TestBox<Int>
    let closedCount: TestBox<Int>

    var result: Result {
        .init(
            state: viewModel.state,
            calls: auth.calls.value,
            events: auth.events.value,
            completedCount: completedCount.value,
            closedCount: closedCount.value,
            isClosed: viewModel.isClosed
        )
    }

    init(failing: [AuthCall: any Error], isClosable: Bool = false) {
        let auth = AuthViewModelFixture(failing: failing)
        let completedCount = TestBox(value: 0)
        let closedCount = TestBox(value: 0)
        self.auth = auth
        self.completedCount = completedCount
        self.closedCount = closedCount
        var onClose: (@MainActor () -> Void)?
        if isClosable {
            onClose = { closedCount.value += 1 }
        }
        viewModel = AccountLinkViewModel(
            entry: .onboarding,
            accountAuthStore: auth.accountAuthStore,
            analyticsClient: auth.analyticsClient,
            tasks: auth.tasks,
            onClose: onClose,
            onCompleted: { completedCount.value += 1 }
        )
    }

    /// 連携しようとしたAppleアカウントがすでに使われていて、切り替えるかの確認を出している
    /// - Parameter failing: 連携のほかに失敗させる操作
    static func presentingExistingAccountAlert(failing: [AuthCall: any Error]) async -> Self {
        let link = AuthCall.linkWithApple(tokenId: "testTokenId", nonce: "testNonce")
        var allFailing = failing
        allFailing[link] = AccountLinkError.credentialAlreadyInUse(authExistingCredential)
        let fixture = Self(failing: allFailing)
        fixture.viewModel.send(.signInWithAppleFinished(.success(authSignInResult)))
        await fixture.auth.tasks.waitUntilIdle()
        return fixture
    }

}
