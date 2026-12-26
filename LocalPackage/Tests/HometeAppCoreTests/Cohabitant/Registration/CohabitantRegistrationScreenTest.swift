//
//  CohabitantRegistrationScreenTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

/// 招待リンクの共有・終了の確認・画面を閉じる
@MainActor
struct CohabitantRegistrationScreenTest {

    private static let savedInvitation = SentCohabitantInvitation(
        accountId: cohabitantRegistrationAccount.id,
        token: cohabitantRegistrationInvitation.token,
        expiresAt: cohabitantRegistrationInvitation.expiresAt
    )

    @Test("「リンクで招待」を押すと、招待を発行して共有シートを出す")
    func inviteTapped() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()

        // Act
        sut.send(.inviteTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        var expectedState = CohabitantRegistrationViewModel.State.scanning()
        expectedState.sharingInvitation = cohabitantRegistrationInvitation
        #expect(CohabitantRegistrationResult(fixture, sut: sut) == .init(
            state: expectedState,
            events: [.cohabitantInvitation(.issued(screen: .cohabitantRegistration, isSuccess: true))],
            sessionCalls: [[]]
        ))
    }

    @Test("招待を発行できなければ、エラーを出して画面に留まる")
    func inviteTapped_failure() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture(.init(issueError: DomainError.noNetwork))
        let sut = await fixture.makeSessionStartedSUT()

        // Act
        sut.send(.inviteTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert
        var expectedState = CohabitantRegistrationViewModel.State.scanning()
        expectedState.error = .noNetwork
        #expect(CohabitantRegistrationResult(fixture, sut: sut) == .init(
            state: expectedState,
            events: [.cohabitantInvitation(.issued(screen: .cohabitantRegistration, isSuccess: false))],
            sessionCalls: [[]]
        ))
    }

    @Test("招待を発行できなかったエラーを閉じても、画面は閉じない")
    func errorDismissed_afterSession() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture(.init(issueError: DomainError.noNetwork))
        let sut = await fixture.makeSessionStartedSUT()
        sut.send(.inviteTapped)
        await fixture.tasks.waitUntilIdle()

        // Act
        sut.send(.errorDismissed)

        // Assert
        #expect(sut.state == .scanning())
    }

    @Test("共有を完了したら、送った招待を記録してセッションを止め、画面を閉じる")
    func shareSheetFinished_completed() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()
        sut.send(.inviteTapped)
        await fixture.tasks.waitUntilIdle()
        fixture.events.value = []
        sut.send(.shareSheetClosed)

        // Act
        sut.send(.shareSheetFinished(cohabitantRegistrationInvitation, isCompleted: true))
        await fixture.tasks.waitUntilIdle()

        // Assert
        #expect(CohabitantRegistrationResult(fixture, sut: sut) == .init(
            state: .init(isClosed: true),
            sessionCalls: [[.stop]],
            savedInvitations: [Self.savedInvitation]
        ))
    }

    @Test("共有をキャンセルしたら、記録せずに画面に留まる")
    func shareSheetFinished_cancelled() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()
        sut.send(.inviteTapped)
        await fixture.tasks.waitUntilIdle()
        fixture.events.value = []
        sut.send(.shareSheetClosed)

        // Act
        sut.send(.shareSheetFinished(cohabitantRegistrationInvitation, isCompleted: false))
        await fixture.tasks.waitUntilIdle()

        // Assert
        #expect(CohabitantRegistrationResult(fixture, sut: sut) == .init(
            state: .scanning(),
            sessionCalls: [[]]
        ))
    }

    @Test("閉じるボタンを押すと、終了するかを確かめる")
    func closeTapped() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()

        // Act
        sut.send(.closeTapped)

        // Assert
        var expectedState = CohabitantRegistrationViewModel.State.scanning()
        expectedState.isPresentingCancelConfirm = true
        #expect(sut.state == expectedState)
    }

    @Test("終了の確認で「終了する」を押すと、セッションを止めて画面を閉じる")
    func cancelConfirmed() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()
        sut.send(.closeTapped)

        // Act
        sut.send(.cancelConfirmed)

        // Assert
        #expect(CohabitantRegistrationResult(fixture, sut: sut) == .init(
            state: .init(isClosed: true),
            sessionCalls: [[.stop]]
        ))
    }

    @Test("終了の確認を閉じると、登録を続ける")
    func cancelConfirmDismissed() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()
        sut.send(.closeTapped)

        // Act
        sut.send(.cancelConfirmDismissed)

        // Assert
        #expect(CohabitantRegistrationResult(fixture, sut: sut) == .init(state: .scanning(), sessionCalls: [[]]))
    }

    @Test("相手がキャンセルしたアラートを閉じても、閉じる要求が無ければ画面に留まる")
    func registrationAlertDismissed() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture(.init(sendError: DomainError.other))
        let sut = await fixture.makeSessionStartedSUT()
        fixture.connection?.deliver(.connected(cohabitantRegistrationPeerID))
        sut.send(.membersConfirmed(isOK: true))

        // Act
        sut.send(.registrationAlertDismissed)

        // Assert
        #expect(sut.state == .scanning(
            connectedPeers: [cohabitantRegistrationPeerID],
            scanning: .init(isConfirmed: true)
        ))
    }

    @Test("招待を発行できず登録に失敗したアラートを閉じると、画面を閉じる")
    func registrationAlertDismissed_registrationFailed() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture(.init(issueError: DomainError.noNetwork))
        let sut = await fixture.makeSessionStartedSUT()
        let peer = cohabitantRegistrationPeerID
        fixture.connection?.deliver(.connected(peer))
        sut.send(.membersConfirmed(isOK: true))
        fixture.connection?.receive(.init(type: .fixedMember(isOK: true)), from: peer)
        // 相手の役割が分かると、リーダーの自分が招待を発行する（失敗する）
        fixture.connection?.receive(.init(type: .preRegistration(role: .follower)), from: peer)
        await fixture.tasks.waitUntilIdle()

        // Act
        sut.send(.registrationAlertDismissed)

        // Assert
        #expect(sut.state == .init(
            myPeerID: cohabitantRegistrationMyPeerID,
            registration: .init(
                phase: .processing(.init(role: .lead(.init()), confirmedRolePeers: [peer])),
                connectedPeers: [peer],
                isDismissRequested: true
            )
        ))
    }

    @Test("状態機械が閉じることを決めた後に画面が隠れても、閉じたままにする")
    func disappeared_afterDismissRequested() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture(.init(issueError: DomainError.noNetwork))
        let sut = await fixture.makeSessionStartedSUT()
        let peer = cohabitantRegistrationPeerID
        fixture.connection?.deliver(.connected(peer))
        sut.send(.membersConfirmed(isOK: true))
        fixture.connection?.receive(.init(type: .fixedMember(isOK: true)), from: peer)
        fixture.connection?.receive(.init(type: .preRegistration(role: .follower)), from: peer)
        await fixture.tasks.waitUntilIdle()
        sut.send(.registrationAlertDismissed)

        // Act
        sut.send(.disappeared)

        // Assert
        #expect(sut.state == .init(isClosed: true))
    }

}
