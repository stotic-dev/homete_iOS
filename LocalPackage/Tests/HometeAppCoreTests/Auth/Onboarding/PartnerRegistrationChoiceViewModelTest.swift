//
//  PartnerRegistrationChoiceViewModelTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

/// パートナー登録のうち、リンクでの招待以外の選択肢（近くの相手と登録・招待された・あとで）
@MainActor
struct PartnerRegistrationChoiceViewModelTest {

    // MARK: 近くの相手と登録

    @Test("「近くの相手と登録」を押したら、P2Pでの登録画面を出す")
    func nearbyTapped() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)

        // Act
        sut.send(.nearbyTapped)

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(
            state: .init(isPresentingCohabitantRegistration: true),
            events: [.onboarding(.partnerRegistrationSelected(.nearby))]
        ))
    }

    @Test("P2Pで登録してから登録画面が閉じたら、次へ進む")
    func cohabitantRegistrationDismissed_joined() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init(account: partnerRegistrationAccount))
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)
        sut.send(.nearbyTapped)
        fixture.accountStore.applyCohabitantId("cohabitantId")

        // Act
        sut.send(.cohabitantRegistrationDismissed)

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(
            state: .init(),
            nexts: [true],
            events: [.onboarding(.partnerRegistrationSelected(.nearby))]
        ))
    }

    @Test("登録画面の中から招待を送ってから閉じたら、招待を送ったとして次へ進む")
    func cohabitantRegistrationDismissed_sentInvitation() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)
        sut.send(.nearbyTapped)
        await fixture.sentInvitationStore.save(onboardingIssuedInvitation, accountId: "accountId")

        // Act
        sut.send(.cohabitantRegistrationDismissed)

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(
            state: .init(),
            nexts: [true],
            events: [.onboarding(.partnerRegistrationSelected(.nearby))],
            savedInvitations: [partnerRegistrationSavedInvitation]
        ))
    }

    @Test("登録しないまま登録画面が閉じたら、選択肢に戻る")
    func cohabitantRegistrationDismissed_notRegistered() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)
        sut.send(.nearbyTapped)

        // Act
        sut.send(.cohabitantRegistrationDismissed)

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(state: .init(), events: [.onboarding(.partnerRegistrationSelected(.nearby))]))
    }

    // MARK: 招待された

    @Test("「招待された」を押してクリップボードに招待リンクがあったら、参加確認を出す")
    func invitedTapped_found() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init(pasteboardURL: onboardingPasteboardInvitationURL))
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)

        // Act
        sut.send(.invitedTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(
            state: .init(),
            pendingInvitationToken: "pastedToken",
            events: [
                .onboarding(.partnerRegistrationSelected(.invited)),
                .cohabitantInvitation(.linkOpened(source: .pasteboard)),
            ]
        ))
    }

    @Test("「招待された」を押してクリップボードに招待リンクが無かったら、見つからなかったことを出す")
    func invitedTapped_notFound() async {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)

        // Act
        sut.send(.invitedTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(
            state: .init(isInvitationNotFound: true),
            events: [
                .onboarding(.partnerRegistrationSelected(.invited)),
                .cohabitantInvitation(.pasteboardChecked(isSuggested: false)),
            ]
        ))
    }

    @Test("参加確認が閉じ始めたら、同じ招待で出し直さないよう未処理の招待を破棄する")
    func cohabitantJoinClosed() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nexts = TestBox(value: [Bool]())
        fixture.pendingInvitationStore.store("linkToken")
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)

        // Act
        sut.send(.cohabitantJoinClosed)

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(state: .init()))
    }

    @Test("招待に参加してから参加確認が閉じたら、次へ進む")
    func cohabitantJoinDismissed_joined() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init(account: partnerRegistrationAccount))
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)
        fixture.accountStore.applyCohabitantId("cohabitantId")

        // Act
        sut.send(.cohabitantJoinDismissed)

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(state: .init(), nexts: [true]))
    }

    @Test("参加を断って参加確認が閉じたら、選択肢に戻る")
    func cohabitantJoinDismissed_declined() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)

        // Act
        sut.send(.cohabitantJoinDismissed)

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(state: .init()))
    }

    // MARK: あとで

    @Test("「あとで」を押したら、パートナー登録で行動しなかったとして次へ進む")
    func laterTapped() {
        // Arrange
        let fixture = OnboardingViewModelFixture(.init())
        let nexts = TestBox(value: [Bool]())
        let sut = makePartnerRegistrationSUT(fixture, nexts: nexts)

        // Act
        sut.send(.laterTapped)

        // Assert
        let actual = PartnerRegistrationResult(fixture, sut: sut, nexts: nexts)
        #expect(actual == .init(
            state: .init(),
            nexts: [false],
            events: [.onboarding(.partnerRegistrationSelected(.later))]
        ))
    }

}
