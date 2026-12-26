//
//  CohabitantRegistrationTestSupport.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain

/// P2P登録の画面の状態と、送ったイベント・セッションへの操作・保存した招待
struct CohabitantRegistrationResult: Equatable {

    let state: CohabitantRegistrationViewModel.State
    let events: [AnalyticsEvent]
    /// 張ったセッションごとの操作。張った順
    let sessionCalls: [[FakeP2PSessionConnection.Call]]
    let savedInvitations: [SentCohabitantInvitation]

    init(
        state: CohabitantRegistrationViewModel.State,
        events: [AnalyticsEvent] = [],
        sessionCalls: [[FakeP2PSessionConnection.Call]] = [],
        savedInvitations: [SentCohabitantInvitation] = []
    ) {
        self.state = state
        self.events = events
        self.sessionCalls = sessionCalls
        self.savedInvitations = savedInvitations
    }

}

extension CohabitantRegistrationResult {

    @MainActor
    init(_ fixture: CohabitantRegistrationViewModelFixture, sut: CohabitantRegistrationViewModel) {
        self.init(
            state: sut.state,
            events: fixture.events.value,
            sessionCalls: fixture.sessions.value.map(\.calls),
            savedInvitations: fixture.savedInvitations.value
        )
    }

}

extension CohabitantRegistrationViewModel.State {

    /// セッションを張り、相手を探している状態
    /// - Parameters:
    ///   - connectedPeers: つながっている相手
    ///   - scanning: メンバーを探している間の状態
    static func scanning(
        connectedPeers: Set<CohabitantRegistrationPeerID> = [],
        scanning: CohabitantRegistrationState.Scanning = .init()
    ) -> Self {
        .init(
            myPeerID: cohabitantRegistrationMyPeerID,
            registration: .init(phase: .scanning(scanning), connectedPeers: connectedPeers)
        )
    }

}
