//
//  OnboardingFlowViewModelTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct OnboardingFlowViewModelTest {

    private static let anonymousAuth = AccountAuthResult(id: "accountId", isAnonymous: true)
    private static let appleAuth = AccountAuthResult(id: "accountId", isAnonymous: false)
    private static let registeredAccount = Account(id: "accountId", userName: "たろう", cohabitantId: nil)
    /// 通知の案内を出し、Apple連携を求めないときのステップの並び
    private static let stepsWithoutLink: [OnboardingStep] = [
        .registration, .partnerRegistration, .notificationPermission, .premiumIntroduction,
    ]

    @Test("始めたら、ニックネームの登録から案内する。Appleでログインして始めた人には連携のステップを並べない")
    func initialState() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())

        // Act
        let sut = makeSUT(fixture, authInfo: Self.appleAuth, finished: TestBox(value: []))

        // Assert
        let actual = FlowResult(sut)
        #expect(actual == .init(
            state: .init(step: .registration, steps: Self.stepsWithoutLink),
            content: .registration
        ))
    }

    @Test("通知の権限が決定済みなら、通知の案内をステップの並びから外す")
    func appeared_notificationDetermined() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init(isNotificationDetermined: true))
        let sut = makeSUT(fixture, authInfo: Self.appleAuth, finished: TestBox(value: []))

        // Act
        sut.send(.appeared)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = FlowResult(sut)
        #expect(actual == .init(
            state: .init(step: .registration, steps: [.registration, .partnerRegistration, .premiumIntroduction]),
            content: .registration
        ))
    }

    @Test("ニックネームを登録したら、登録したアカウントでパートナー登録へ進む")
    func registered() async throws {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let sut = makeSUT(fixture, authInfo: Self.anonymousAuth, finished: TestBox(value: []))
        let registration = try #require(sut.registration)

        // Act
        registration.send(.registerTapped(.init(value: "たろう")))
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = FlowResult(sut)
        #expect(actual == .init(
            state: .init(step: .partnerRegistration, steps: Self.stepsWithoutLink),
            content: .partnerRegistration,
            registeredAccount: Self.registeredAccount
        ))
    }

    @Test("匿名のままパートナー登録で招待を送ったら、Apple連携のステップを並べてそこへ進む")
    func partnerRegistered_anonymous() async throws {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let sut = makeSUT(fixture, authInfo: Self.anonymousAuth, finished: TestBox(value: []))
        let partnerRegistration = try await registerAccount(sut, fixture: fixture)
        partnerRegistration.send(.shareSheetFinished(onboardingIssuedInvitation, isCompleted: true))
        await fixture.tasks.waitUntilIdle()

        // Act
        partnerRegistration.send(.nextAfterShareTapped)

        // Assert
        let actual = FlowResult(sut)
        #expect(actual == .init(
            state: .init(
                step: .accountLink,
                steps: [
                    .registration, .partnerRegistration, .accountLink, .notificationPermission, .premiumIntroduction,
                ]
            ),
            content: .accountLink(isClosable: false),
            registeredAccount: Self.registeredAccount
        ))
    }

    @Test("匿名でもパートナー登録を「あとで」にしたら、Apple連携を求めずに次へ進む")
    func partnerRegistrationSkipped_anonymous() async throws {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let sut = makeSUT(fixture, authInfo: Self.anonymousAuth, finished: TestBox(value: []))
        let partnerRegistration = try await registerAccount(sut, fixture: fixture)

        // Act
        partnerRegistration.send(.laterTapped)

        // Assert
        let actual = FlowResult(sut)
        #expect(actual == .init(
            state: .init(step: .notificationPermission, steps: Self.stepsWithoutLink),
            content: .notificationPermission,
            registeredAccount: Self.registeredAccount
        ))
    }

    @Test("最後のステップを終えたら、最新のアカウントでログイン状態に入る")
    func finished() async throws {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init(isNotificationDetermined: true))
        let finished = TestBox(value: [LoginContext]())
        let sut = makeSUT(fixture, authInfo: Self.appleAuth, finished: finished)
        sut.send(.appeared)
        await fixture.tasks.waitUntilIdle()
        let partnerRegistration = try await registerAccount(sut, fixture: fixture)
        fixture.accountStore.applyCohabitantId("cohabitantId")
        partnerRegistration.send(.cohabitantJoinDismissed)
        let premiumIntroduction = try #require(sut.premiumIntroduction)

        // Act
        premiumIntroduction.send(.skipTapped)

        // Assert
        let expectedAccount = Account(id: "accountId", userName: "たろう", cohabitantId: "cohabitantId")
        #expect(finished.value == [.init(account: expectedAccount, isAnonymous: false)])
    }

}

private extension OnboardingFlowViewModelTest {

    func makeSUT(
        _ fixture: OnboardingViewModelFixture,
        authInfo: AccountAuthResult,
        finished: TestBox<[LoginContext]>
    ) -> OnboardingFlowViewModel {
        OnboardingFlowViewModel(
            authInfo: authInfo,
            dependencies: fixture.dependencies,
            tasks: fixture.tasks,
            onFinish: { finished.value.append($0) }
        )
    }

    /// ニックネームを登録して、パートナー登録の画面まで進める
    func registerAccount(
        _ sut: OnboardingFlowViewModel,
        fixture: OnboardingViewModelFixture
    ) async throws -> PartnerRegistrationViewModel {
        let registration = try #require(sut.registration)
        registration.send(.registerTapped(.init(value: "たろう")))
        await fixture.tasks.waitUntilIdle()
        return try #require(sut.partnerRegistration)
    }

}

/// 今のステップの画面を、比べられる形にしたもの
private enum StepContentKind: Equatable {

    case registration
    case partnerRegistration
    case accountLink(isClosable: Bool)
    case premiumIntroduction
    case notificationPermission

}

private struct FlowResult: Equatable {

    let state: OnboardingFlowViewModel.State
    let content: StepContentKind?
    var registeredAccount: Account?

}

private extension FlowResult {

    @MainActor
    init(_ sut: OnboardingFlowViewModel) {
        let content: StepContentKind? = switch sut.content {
        case .registration: .registration
        case .partnerRegistration: .partnerRegistration
        case let .accountLink(accountLink): .accountLink(isClosable: accountLink.isClosable)
        case .premiumIntroduction: .premiumIntroduction
        case .notificationPermission: .notificationPermission
        case nil: nil
        }
        self.init(state: sut.state, content: content, registeredAccount: sut.registeredAccount)
    }

}

private extension OnboardingFlowViewModel {

    var registration: RegistrationAccountViewModel? {
        guard case let .registration(viewModel) = content else { return nil }
        return viewModel
    }

    var partnerRegistration: PartnerRegistrationViewModel? {
        guard case let .partnerRegistration(viewModel) = content else { return nil }
        return viewModel
    }

    var premiumIntroduction: PremiumIntroductionViewModel? {
        guard case let .premiumIntroduction(viewModel) = content else { return nil }
        return viewModel
    }

}
