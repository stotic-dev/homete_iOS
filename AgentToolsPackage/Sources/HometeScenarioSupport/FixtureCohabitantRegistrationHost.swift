//
//  FixtureCohabitantRegistrationHost.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain
import HometeIntrospection

/// 近くの相手とP2Pで登録する画面を開く元の画面の代役
///
/// iOSの`CohabitantRegistrationView`と同じく、出したら`appeared`、相手を探す画面が出たら`scanningAppeared`、
/// 閉じることになったら（`isFinished`）`disappeared`を送ってから片付ける
@MainActor
public final class FixtureCohabitantRegistrationHost: CohabitantRegistrationHosting {

    public let accountStore: AccountStore
    public private(set) var registration: CohabitantRegistrationViewModel?

    public var partnerState: CohabitantRegistrationState {
        backend.partnerState
    }

    private let backend: FixtureP2PBackend
    private let sentInvitationStore: SentInvitationStore
    private let tasks: TaskTracker
    /// 相手を探す画面を出しているか
    private var isScanningShown = false

    init(backend: FixtureP2PBackend, sentInvitationStore: SentInvitationStore, tasks: TaskTracker) {
        self.backend = backend
        self.sentInvitationStore = sentInvitationStore
        self.tasks = tasks
        let account = Scenario.account
        accountStore = AccountStore(
            accountInfoClient: backend.accountInfoClient,
            account: Account(id: account.id, userName: account.userName, cohabitantId: nil)
        )
    }

    public func openRegistration() {
        guard registration == nil, let account = accountStore.account else { return }
        let registration = CohabitantRegistrationViewModel(
            account: account,
            dependencies: .init(
                analyticsClient: .init(),
                cohabitantInvitationClient: backend.cohabitantInvitationClient,
                p2pSessionClient: backend.p2pSessionClient,
                isInvitationAvailable: true,
                accountStore: accountStore,
                sentInvitationStore: sentInvitationStore
            ),
            tasks: tasks
        )
        self.registration = registration
        registration.send(.appeared)
    }

    public func tick() {
        registration?.send(.tick)
        backend.tick()
    }

    public func didSettle() {
        guard let registration else { return }
        if registration.state.isFinished {
            if isScanningShown {
                registration.send(.scanningDisappeared)
                isScanningShown = false
            }
            registration.send(.disappeared)
            self.registration = nil
            return
        }
        let isScanning = if case .scanning = registration.state.registration?.phase { true } else { false }
        guard isScanning != isScanningShown else { return }
        isScanningShown = isScanning
        registration.send(isScanning ? .scanningAppeared : .scanningDisappeared)
    }

}
