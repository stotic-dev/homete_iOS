//
//  CohabitantRegistrationSessionTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

/// アカウントの確認・セッションを張る・止める・出来事を状態機械へ写す
@MainActor
struct CohabitantRegistrationSessionTest {

    private static let peer = cohabitantRegistrationPeerID

    @Test("画面を出すと、アカウントを確かめてからセッションを張り、登録の開始を記録する")
    func appeared() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = fixture.makeSUT()

        // Act
        sut.send(.appeared)
        await fixture.tasks.waitUntilIdle()

        // Assert
        #expect(CohabitantRegistrationResult(fixture, sut: sut) == .init(
            state: .scanning(),
            events: [.cohabitantRegistration(.started(method: .p2p))],
            sessionCalls: [[]]
        ))
    }

    @Test("アカウントを確かめられなければ、セッションを張らずにエラーを出す")
    func appeared_reloadFailure() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture(.init(reloadError: DomainError.noNetwork))
        let sut = fixture.makeSUT()

        // Act
        sut.send(.appeared)
        await fixture.tasks.waitUntilIdle()

        // Assert
        #expect(CohabitantRegistrationResult(fixture, sut: sut) == .init(
            state: .init(error: .noNetwork),
            events: [.cohabitantRegistration(.started(method: .p2p))]
        ))
    }

    @Test("アカウントを確かめられなかったエラーを閉じると、画面を閉じる")
    func errorDismissed_beforeSession() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture(.init(reloadError: DomainError.noNetwork))
        let sut = fixture.makeSUT()
        sut.send(.appeared)
        await fixture.tasks.waitUntilIdle()

        // Act
        sut.send(.errorDismissed)

        // Assert
        #expect(sut.state == .init(isClosed: true))
    }

    @Test("相手を探す画面を出すと、探すのを始める")
    func scanningAppeared() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()

        // Act
        sut.send(.scanningAppeared)

        // Assert
        #expect(fixture.connection?.calls == [.startScan])
    }

    @Test("相手を探す画面を消すと、探すのをやめる")
    func scanningDisappeared() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()
        sut.send(.scanningAppeared)

        // Act
        sut.send(.scanningDisappeared)

        // Assert
        #expect(fixture.connection?.calls == [.startScan, .finishScan])
    }

    @Test("相手とつながると、つながっている相手に入れ、相手が見つかったことを記録する")
    func connected() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()

        // Act
        fixture.connection?.deliver(.connected(Self.peer))

        // Assert
        #expect(CohabitantRegistrationResult(fixture, sut: sut) == .init(
            state: .scanning(connectedPeers: [Self.peer]),
            events: [.cohabitantRegistration(.peerFound)],
            sessionCalls: [[]]
        ))
    }

    @Test("相手と切れると、つながっている相手から外す")
    func disconnected() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()
        fixture.connection?.deliver(.connected(Self.peer))

        // Act
        fixture.connection?.deliver(.disconnected(Self.peer))

        // Assert
        #expect(sut.state == .scanning())
    }

    @Test("見つかった相手で登録すると決めたら、メンバーが確定したことを相手に送る")
    func membersConfirmed() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()
        fixture.connection?.deliver(.connected(Self.peer))

        // Act
        sut.send(.membersConfirmed(isOK: true))

        // Assert
        #expect(CohabitantRegistrationResult(fixture, sut: sut) == .init(
            state: .scanning(connectedPeers: [Self.peer], scanning: .init(isConfirmed: true)),
            events: [.cohabitantRegistration(.peerFound)],
            sessionCalls: [[.send(.init(type: .fixedMember(isOK: true)), to: [Self.peer])]]
        ))
    }

    @Test("送信に失敗したら、接続エラーのアラートを出す")
    func membersConfirmed_sendFailure() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture(.init(sendError: DomainError.other))
        let sut = await fixture.makeSessionStartedSUT()
        fixture.connection?.deliver(.connected(Self.peer))

        // Act
        sut.send(.membersConfirmed(isOK: true))

        // Assert
        #expect(sut.state == .init(
            myPeerID: cohabitantRegistrationMyPeerID,
            registration: .init(
                phase: .scanning(.init(isConfirmed: true)),
                connectedPeers: [Self.peer],
                alert: .sendFailed
            )
        ))
    }

    @Test("互いにメンバーを確定したら登録処理に入り、1秒ごとの送り直しで自分の役割を相手に送る")
    func tick_afterBothConfirmed() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()
        fixture.connection?.deliver(.connected(Self.peer))
        sut.send(.membersConfirmed(isOK: true))
        fixture.connection?.receive(.init(type: .fixedMember(isOK: true)), from: Self.peer)

        // Act
        sut.send(.tick)

        // Assert
        #expect(CohabitantRegistrationResult(fixture, sut: sut) == .init(
            state: .init(
                myPeerID: cohabitantRegistrationMyPeerID,
                registration: .init(phase: .processing(.init(role: .lead(.init()))), connectedPeers: [Self.peer])
            ),
            events: [.cohabitantRegistration(.peerFound)],
            sessionCalls: [[
                .send(.init(type: .fixedMember(isOK: true)), to: [Self.peer]),
                .send(.init(type: .preRegistration(role: .lead)), to: [Self.peer]),
            ]]
        ))
    }

    @Test("解読できないデータが届いても、落とさずに捨てる")
    func received_undecodable() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()
        fixture.connection?.deliver(.connected(Self.peer))

        // Act
        fixture.connection?.deliver(.received(.init("broken".utf8), from: Self.peer))

        // Assert
        #expect(sut.state == .scanning(connectedPeers: [Self.peer]))
    }

    @Test("画面が隠れたらセッションを止め、登録の進み具合を捨てる")
    func disappeared() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()
        fixture.connection?.deliver(.connected(Self.peer))

        // Act
        sut.send(.disappeared)

        // Assert
        #expect(CohabitantRegistrationResult(fixture, sut: sut) == .init(
            state: .init(),
            events: [.cohabitantRegistration(.peerFound)],
            sessionCalls: [[.stop]]
        ))
    }

    @Test("隠れた画面をまた出すと、アカウントを確かめ直して新しいセッションを張る")
    func appeared_afterDisappeared() async {
        // Arrange
        let fixture = CohabitantRegistrationViewModelFixture()
        let sut = await fixture.makeSessionStartedSUT()
        sut.send(.disappeared)

        // Act
        sut.send(.appeared)
        await fixture.tasks.waitUntilIdle()

        // Assert
        #expect(CohabitantRegistrationResult(fixture, sut: sut) == .init(
            state: .scanning(),
            events: [.cohabitantRegistration(.started(method: .p2p))],
            sessionCalls: [[.stop], []]
        ))
    }

}
