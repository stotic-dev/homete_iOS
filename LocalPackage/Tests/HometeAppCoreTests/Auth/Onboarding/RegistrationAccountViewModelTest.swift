//
//  RegistrationAccountViewModelTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct RegistrationAccountViewModelTest {

    private static let authInfo = AccountAuthResult(id: "accountId", isAnonymous: true)

    @Test("ニックネームを登録できたら、登録したアカウントを渡して次へ進む")
    func registerTapped_success() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let registered = TestBox(value: [Account]())
        let sut = RegistrationAccountViewModel(
            authInfo: Self.authInfo,
            authSubscriptionSyncUseCase: fixture.dependencies.authSubscriptionSyncUseCase,
            tasks: fixture.tasks,
            onRegistered: { registered.value.append($0) }
        )

        // Act
        sut.send(.registerTapped(.init(value: "たろう")))
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = RegistrationResult(state: sut.state, registered: registered.value)
        #expect(actual == .init(
            state: .init(),
            registered: [.init(id: "accountId", userName: "たろう", cohabitantId: nil)]
        ))
    }

    @Test("ニックネームの登録に失敗したら、通信中の表示を畳んでこの画面に残る")
    func registerTapped_failure() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init(registerError: DomainError.noNetwork))
        let registered = TestBox(value: [Account]())
        let sut = RegistrationAccountViewModel(
            authInfo: Self.authInfo,
            authSubscriptionSyncUseCase: fixture.dependencies.authSubscriptionSyncUseCase,
            tasks: fixture.tasks,
            onRegistered: { registered.value.append($0) }
        )

        // Act
        sut.send(.registerTapped(.init(value: "たろう")))
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = RegistrationResult(state: sut.state, registered: registered.value)
        #expect(actual == .init(state: .init(), registered: []))
    }

    @Test("登録している間は、ボタンを押しても登録し直さない")
    func registerTapped_whileLoading() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let registered = TestBox(value: [Account]())
        let sut = RegistrationAccountViewModel(
            authInfo: Self.authInfo,
            authSubscriptionSyncUseCase: fixture.dependencies.authSubscriptionSyncUseCase,
            tasks: fixture.tasks,
            onRegistered: { registered.value.append($0) }
        )
        sut.send(.registerTapped(.init(value: "たろう")))

        // Act
        sut.send(.registerTapped(.init(value: "はなこ")))
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = RegistrationResult(state: sut.state, registered: registered.value)
        #expect(actual == .init(
            state: .init(),
            registered: [.init(id: "accountId", userName: "たろう", cohabitantId: nil)]
        ))
    }

}

private struct RegistrationResult: Equatable {

    let state: RegistrationAccountViewModel.State
    let registered: [Account]

}
