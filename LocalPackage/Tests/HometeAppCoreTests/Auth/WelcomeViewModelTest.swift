//
//  WelcomeViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct WelcomeViewModelTest {

    // MARK: 招待の案内

    @Test("招待の概要を取得できたら、招待者名つきの案内を出す")
    func invitationTokenChanged_success() async {
        // Arrange
        let fetchedTokens = TestBox(value: [String]())
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = makeViewModel(fixture, fetch: { token in
            fetchedTokens.value.append(token)
            return .init(inviterName: "たろう", expiresAt: Date(timeIntervalSince1970: 100))
        })

        // Act
        sut.send(.invitationTokenChanged("test-token"))
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = InvitationResult(state: sut.state, fetchedTokens: fetchedTokens.value)
        #expect(actual == .init(state: .init(invitation: .invited(inviterName: "たろう")), fetchedTokens: ["test-token"]))
    }

    @Test(
        "招待者の名前が無い・空のときは、名前なしの案内を出す",
        arguments: [nil, ""] as [String?]
    )
    func invitationTokenChanged_noInviterName(inviterName: String?) async {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = makeViewModel(fixture, fetch: { _ in
            .init(inviterName: inviterName, expiresAt: Date(timeIntervalSince1970: 100))
        })

        // Act
        sut.send(.invitationTokenChanged("test-token"))
        await fixture.tasks.waitUntilIdle()

        // Assert
        #expect(sut.state == .init(invitation: .invited(inviterName: nil)))
    }

    @Test(
        "取得に失敗した・無効な招待のときは、案内を出さない",
        arguments: [
            CohabitantInvitationError.notFound,
            CohabitantInvitationError.expired,
            DomainError.noNetwork,
        ] as [any Error]
    )
    func invitationTokenChanged_failure(error: any Error) async {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = makeViewModel(fixture, fetch: { _ in throw error })

        // Act
        sut.send(.invitationTokenChanged("test-token"))
        await fixture.tasks.waitUntilIdle()

        // Assert
        #expect(sut.state == .init(invitation: .none))
    }

    @Test("招待トークンが無くなったら、取得せずに案内を消す")
    func invitationTokenChanged_noToken() async {
        // Arrange
        let fetchedTokens = TestBox(value: [String]())
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = makeViewModel(fixture, fetch: { token in
            fetchedTokens.value.append(token)
            return .init(inviterName: "たろう", expiresAt: Date(timeIntervalSince1970: 100))
        })
        sut.send(.invitationTokenChanged("test-token"))
        await fixture.tasks.waitUntilIdle()

        // Act
        sut.send(.invitationTokenChanged(nil))
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = InvitationResult(state: sut.state, fetchedTokens: fetchedTokens.value)
        #expect(actual == .init(state: .init(invitation: .none), fetchedTokens: ["test-token"]))
    }

    @Test("前の招待トークンの取得が後から終わっても、新しいトークンの案内を上書きしない")
    func invitationTokenChanged_staleResult() async {
        // Arrange
        let (fetchResumed, fetchResumedContinuation) = AsyncStream<Void>.makeStream()
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = makeViewModel(fixture, fetch: { token in
            guard token == "token-a" else {
                return .init(inviterName: "はなこ", expiresAt: Date(timeIntervalSince1970: 100))
            }
            for await _ in fetchResumed {
                break
            }
            return .init(inviterName: "たろう", expiresAt: Date(timeIntervalSince1970: 100))
        })
        sut.send(.invitationTokenChanged("token-a"))

        // Act
        sut.send(.invitationTokenChanged("token-b"))
        fetchResumedContinuation.yield()
        await fixture.tasks.waitUntilIdle()

        // Assert
        #expect(sut.state == .init(invitation: .invited(inviterName: "はなこ")))
    }

    // MARK: はじめる

    @Test("「はじめる」を押したら、匿名でサインインして通信中の表示のまま待つ")
    func startTapped_success() async {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = makeViewModel(fixture)

        // Act
        sut.send(.startTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = StartResult(state: sut.state, calls: fixture.calls.value)
        #expect(actual == .init(state: .init(isLoading: true), calls: [.signInAnonymously]))
    }

    @Test("匿名でのサインインに失敗したら、通信中の表示を畳んでエラーを出す")
    func startTapped_failure() async {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [.signInAnonymously: DomainError.noNetwork])
        let sut = makeViewModel(fixture)

        // Act
        sut.send(.startTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = StartResult(state: sut.state, calls: fixture.calls.value)
        #expect(actual == .init(state: .init(error: .noNetwork), calls: [.signInAnonymously]))
    }

    @Test("サインインの途中に「はじめる」をもう一度押しても、サインインし直さない")
    func startTapped_whileLoading() async {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = makeViewModel(fixture)
        sut.send(.startTapped)

        // Act
        sut.send(.startTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = StartResult(state: sut.state, calls: fixture.calls.value)
        #expect(actual == .init(state: .init(isLoading: true), calls: [.signInAnonymously]))
    }

    // MARK: ログインのシート

    @Test("「すでにアカウントをお持ちの方」を押したら、Apple IDでのログインをシートで出す")
    func existingAccountTapped() {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = makeViewModel(fixture)

        // Act
        sut.send(.existingAccountTapped)

        // Assert
        let actual = LoginSheetResult(state: sut.state, loginState: sut.login?.state)
        #expect(actual == .init(state: .init(), loginState: .init()))
    }

    @Test("ログインのシートを閉じたら、シートを消す")
    func loginDismissed() {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = makeViewModel(fixture)
        sut.send(.existingAccountTapped)

        // Act
        sut.send(.loginDismissed)

        // Assert
        let actual = LoginSheetResult(state: sut.state, loginState: sut.login?.state)
        #expect(actual == .init(state: .init(), loginState: nil))
    }

    @Test("ログインのシートを出して閉じた後も、説明画面の操作を受け付ける")
    func startTapped_afterLoginDismissed() async {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = makeViewModel(fixture)
        sut.send(.existingAccountTapped)
        sut.send(.loginDismissed)

        // Act
        sut.send(.startTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = StartResult(state: sut.state, calls: fixture.calls.value)
        #expect(actual == .init(state: .init(isLoading: true), calls: [.signInAnonymously]))
    }

    // MARK: アカウントの取得の失敗

    @Test("サインインの後にアカウントを取得できなかったら、通信中の表示を畳んでエラーを出す")
    func accountLoadFailed() async {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = makeViewModel(fixture)
        sut.send(.startTapped)
        await fixture.tasks.waitUntilIdle()

        // Act
        sut.send(.accountLoadFailed(.accountNotFound))

        // Assert
        #expect(sut.state == .init(error: .accountNotFound))
    }

    @Test("ログインのシートを出しているときにアカウントを取得できなかったら、シートにエラーを出す")
    func accountLoadFailed_whilePresentingLogin() {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = makeViewModel(fixture)
        sut.send(.existingAccountTapped)

        // Act
        sut.send(.accountLoadFailed(.accountNotFound))

        // Assert
        let actual = LoginSheetResult(state: sut.state, loginState: sut.login?.state)
        #expect(actual == .init(state: .init(), loginState: .init(error: .accountNotFound)))
    }

    @Test("エラーを閉じたら、エラーを消す")
    func errorDismissed() {
        // Arrange
        let fixture = AuthViewModelFixture(failing: [:])
        let sut = makeViewModel(fixture)
        sut.send(.accountLoadFailed(.accountNotFound))

        // Act
        sut.send(.errorDismissed)

        // Assert
        #expect(sut.state == .init())
    }

}

private extension WelcomeViewModelTest {

    /// - Parameter fetch: 招待の概要の取得。渡さなければ呼ばれたら記録する
    func makeViewModel(
        _ fixture: AuthViewModelFixture,
        fetch: (@Sendable (String) async throws -> CohabitantInvitationSummary)? = nil
    ) -> WelcomeViewModel {
        WelcomeViewModel(
            accountAuthStore: fixture.accountAuthStore,
            cohabitantInvitationClient: .init(fetch: fetch ?? { _ in
                Issue.record("招待の概要を取得した")
                return .preview
            }),
            tasks: fixture.tasks
        )
    }

}

private struct InvitationResult: Equatable {

    let state: WelcomeViewModel.State
    let fetchedTokens: [String]

}

private struct StartResult: Equatable {

    let state: WelcomeViewModel.State
    let calls: [AuthCall]

}

private struct LoginSheetResult: Equatable {

    let state: WelcomeViewModel.State
    let loginState: LoginViewModel.State?

}
