//
//  PartnerRegistrationViewModelTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

/// パートナー登録のうち、リンクでの招待（発行・共有シート・送ったかの確認）
@MainActor
struct PartnerRegistrationViewModelTest {

    // MARK: リンクで招待

    @Test("「リンクで招待」を押して招待を発行できたら、共有シートを出す")
    func inviteTapped_success() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)

        // Act
        sut.send(.inviteTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(
            state: .init(sharingInvitation: onboardingIssuedInvitation),
            events: [
                .onboarding(.partnerRegistrationSelected(.invite)),
                .cohabitantInvitation(.issued(screen: .onboarding, isSuccess: true)),
            ]
        ))
    }

    @Test("招待の発行に失敗したら、通信中の表示を畳んでエラーを出す")
    func inviteTapped_failure() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init(issueError: DomainError.noNetwork))
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)

        // Act
        sut.send(.inviteTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(
            state: .init(error: .noNetwork),
            events: [
                .onboarding(.partnerRegistrationSelected(.invite)),
                .cohabitantInvitation(.issued(screen: .onboarding, isSuccess: false)),
            ]
        ))
    }

    @Test("エラーを閉じたら、エラーの表示を消す")
    func errorDismissed() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init(issueError: DomainError.noNetwork))
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)
        sut.send(.inviteTapped)
        await fixture.tasks.waitUntilIdle()

        // Act
        sut.send(.errorDismissed)

        // Assert
        #expect(sut.state == .init())
    }

    @Test("共有を完了して共有シートが閉じたら、送った招待を保存して「次へ」を出す。自動では次へ進まない")
    func shareSheetFinished_completed() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)
        sut.send(.inviteTapped)
        await fixture.tasks.waitUntilIdle()

        // Act
        sut.send(.shareSheetFinished(onboardingIssuedInvitation, isCompleted: true))
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(
            state: .init(hasSharedInvitation: true),
            events: Self.inviteEvents,
            savedInvitations: [partnerRegistrationSavedInvitation]
        ))
    }

    @Test("共有を完了したと分からないまま共有シートが閉じたら、送れたかを尋ねる")
    func shareSheetFinished_notCompleted() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)
        sut.send(.inviteTapped)
        await fixture.tasks.waitUntilIdle()

        // Act
        sut.send(.shareSheetFinished(onboardingIssuedInvitation, isCompleted: false))

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(
            state: .init(unconfirmedInvitation: onboardingIssuedInvitation),
            events: Self.inviteEvents
        ))
    }

    @Test("送れたかを尋ねているときに「送った」を押したら、送った招待を保存して次へ進む")
    func sentInvitationTapped() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)
        sut.send(.inviteTapped)
        await fixture.tasks.waitUntilIdle()
        sut.send(.shareSheetFinished(onboardingIssuedInvitation, isCompleted: false))

        // Act
        sut.send(.sentInvitationTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(
            state: .init(hasSharedInvitation: true),
            nexts: [true],
            events: Self.inviteEvents,
            savedInvitations: [partnerRegistrationSavedInvitation]
        ))
    }

    @Test("共有を完了した後に「次へ」を押したら、パートナー登録で行動したとして次へ進む")
    func nextAfterShareTapped() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)
        sut.send(.inviteTapped)
        await fixture.tasks.waitUntilIdle()
        sut.send(.shareSheetFinished(onboardingIssuedInvitation, isCompleted: true))
        await fixture.tasks.waitUntilIdle()

        // Act
        sut.send(.nextAfterShareTapped)

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(
            state: .init(hasSharedInvitation: true),
            nexts: [true],
            events: Self.inviteEvents,
            savedInvitations: [partnerRegistrationSavedInvitation]
        ))
    }

}

private extension PartnerRegistrationViewModelTest {

    static let inviteEvents: [AnalyticsEvent] = [
        .onboarding(.partnerRegistrationSelected(.invite)),
        .cohabitantInvitation(.issued(screen: .onboarding, isSuccess: true)),
    ]

}
