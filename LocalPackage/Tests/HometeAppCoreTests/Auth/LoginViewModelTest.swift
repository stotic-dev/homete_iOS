//
//  LoginViewModelTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct LoginViewModelTest {

    private static let signIn = AuthCall.signIn(tokenId: "testTokenId", nonce: "testNonce")

    @Test("Appleでサインインできたら、ログインして通信中の表示のまま待つ")
    func signInWithApple_success() async {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = LoginViewModel(accountAuthStore: fixture.accountAuthStore, tasks: fixture.tasks)

        // Act
        sut.send(.signInWithAppleFinished(.success(authSignInResult)))
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = LoginResult(state: sut.state, calls: fixture.calls.value, events: fixture.events.value)
        #expect(actual == .init(
            state: .init(isLoading: true),
            calls: [Self.signIn],
            events: [.login(isSuccess: true)]
        ))
    }

    @Test("ログインに失敗したら、通信中の表示を畳んでエラーを出す")
    func signInWithApple_loginFails() async {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [Self.signIn: DomainError.noNetwork])
        let sut = LoginViewModel(accountAuthStore: fixture.accountAuthStore, tasks: fixture.tasks)

        // Act
        sut.send(.signInWithAppleFinished(.success(authSignInResult)))
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = LoginResult(state: sut.state, calls: fixture.calls.value, events: fixture.events.value)
        #expect(actual == .init(
            state: .init(error: .noNetwork),
            calls: [Self.signIn],
            events: [.login(isSuccess: false)]
        ))
    }

    @Test("Appleのシートを自分で閉じたら、記録だけしてエラーを出さない")
    func signInWithApple_canceled() {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = LoginViewModel(accountAuthStore: fixture.accountAuthStore, tasks: fixture.tasks)

        // Act
        sut.send(.signInWithAppleFinished(.failure(.canceled)))

        // Assert
        let actual = LoginResult(state: sut.state, calls: fixture.calls.value, events: fixture.events.value)
        #expect(actual == .init(state: .init(), calls: [], events: [.login(signInWithAppleFailure: .canceled)]))
    }

    @Test("Appleのシートで失敗したら、記録して認証のエラーを出す")
    func signInWithApple_failed() {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = LoginViewModel(accountAuthStore: fixture.accountAuthStore, tasks: fixture.tasks)

        // Act
        sut.send(.signInWithAppleFinished(.failure(.failed(.invalidCredential))))

        // Assert
        let actual = LoginResult(state: sut.state, calls: fixture.calls.value, events: fixture.events.value)
        #expect(actual == .init(
            state: .init(error: .failAuth),
            calls: [],
            events: [.login(signInWithAppleFailure: .failed(.invalidCredential))]
        ))
    }

    @Test("サインインの後にアカウントを取得できなかったら、通信中の表示を畳んでエラーを出す")
    func accountLoadFailed() async {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = LoginViewModel(accountAuthStore: fixture.accountAuthStore, tasks: fixture.tasks)
        sut.send(.signInWithAppleFinished(.success(authSignInResult)))
        await fixture.tasks.waitUntilIdle()

        // Act
        sut.send(.accountLoadFailed(.accountNotFound))

        // Assert
        #expect(sut.state == .init(error: .accountNotFound))
    }

    @Test("エラーを閉じたら、エラーを消す")
    func errorDismissed() {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = LoginViewModel(accountAuthStore: fixture.accountAuthStore, tasks: fixture.tasks)
        sut.send(.signInWithAppleFinished(.failure(.failed(.invalidCredential))))

        // Act
        sut.send(.errorDismissed)

        // Assert
        #expect(sut.state == .init())
    }

    @Test("画面が消えた後に届いたログインの結果は反映しない")
    func close_ignoresLoginResult() async {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [Self.signIn: DomainError.noNetwork])
        let sut = LoginViewModel(accountAuthStore: fixture.accountAuthStore, tasks: fixture.tasks)
        sut.send(.signInWithAppleFinished(.success(authSignInResult)))

        // Act
        sut.close()
        await fixture.tasks.waitUntilIdle()

        // Assert
        #expect(sut.state == .init(isLoading: true))
    }

}

private struct LoginResult: Equatable {

    let state: LoginViewModel.State
    let calls: [AuthCall]
    let events: [AnalyticsEvent]

}
