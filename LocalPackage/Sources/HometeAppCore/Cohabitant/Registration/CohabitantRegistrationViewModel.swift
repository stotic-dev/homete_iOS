//
//  CohabitantRegistrationViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 近くの相手とP2Pで同居人登録をする画面の状態と、アカウントの確認・セッション・招待リンクの共有
///
/// iOSの`CohabitantRegistrationView`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// 入口でFirestore上のアカウントを確かめてから`P2PSessionClient`でセッションを張り、届いた出来事を
/// `CohabitantRegistrationStore`のイベントへ写す。登録の進め方（役割決め・招待の受け渡し・完了の待ち合わせ）は状態機械が持つ。
/// 役割の通知を送り直す1秒ごとの`tick`は、iOSの画面のTimerから操作として送る（CLI・行動テストでは明示的に送る）
@MainActor
@Observable
public final class CohabitantRegistrationViewModel {

    public struct State: Equatable, Sendable {

        /// 全画面の通信中の表示を出しているか（入口のアカウントの確認・招待の発行）
        public var isLoading: Bool
        /// 張ったセッションの自分のピアID。アカウントを確かめるまではセッションを張らないためnil
        public var myPeerID: CohabitantRegistrationPeerID?
        /// 登録の進み具合（つながっている相手を含む）。セッションを張るまではnil
        public var registration: CohabitantRegistrationState?
        /// 共有シートで共有している招待。出していなければnil
        public var sharingInvitation: CohabitantInvitation?
        /// 出しているエラー。閉じたらnilに戻す
        /// - Note: アカウントを確かめられなかったときのエラーは、閉じたら画面ごと閉じる
        public var error: DomainError?
        /// 登録を終了するかの確認を出しているか
        public var isPresentingCancelConfirm: Bool
        /// 閉じる操作で閉じたか
        public var isClosed: Bool

        public init(
            isLoading: Bool = false,
            myPeerID: CohabitantRegistrationPeerID? = nil,
            registration: CohabitantRegistrationState? = nil,
            sharingInvitation: CohabitantInvitation? = nil,
            error: DomainError? = nil,
            isPresentingCancelConfirm: Bool = false,
            isClosed: Bool = false
        ) {
            self.isLoading = isLoading
            self.myPeerID = myPeerID
            self.registration = registration
            self.sharingInvitation = sharingInvitation
            self.error = error
            self.isPresentingCancelConfirm = isPresentingCancelConfirm
            self.isClosed = isClosed
        }

        /// 画面を閉じるか。閉じる操作のほか、状態機械が閉じることを決めたとき（相手のキャンセルなど）
        public var isFinished: Bool {
            isClosed || registration?.isDismissRequested == true
        }

    }

    public enum Action: Equatable, Sendable {

        /// 画面を出した。アカウントを確かめてからセッションを張る
        case appeared
        /// 画面が隠れた。セッションを止める
        case disappeared
        /// 相手を探す画面を出した
        case scanningAppeared
        /// 相手を探す画面が隠れた
        case scanningDisappeared
        /// 役割の通知を送り直す時刻になった（1秒ごと）
        case tick
        /// 見つかった相手で登録するか（`true`）、やめるか（`false`）を選んだ
        case membersConfirmed(isOK: Bool)
        /// 登録のエラーのアラートを閉じた
        case registrationAlertDismissed
        /// 「リンクで招待」を押した。招待を発行して共有シートを出す
        case inviteTapped
        /// 共有シートが閉じ始めた
        case shareSheetClosed
        /// 共有シートが閉じ終わった
        /// - Parameter isCompleted: 共有を完了したと共有先が伝えてきたか
        case shareSheetFinished(CohabitantInvitation, isCompleted: Bool)
        /// 閉じるボタンを押した。終了するかを確かめる
        case closeTapped
        /// 終了の確認で「終了する」を押した
        case cancelConfirmed
        /// 終了の確認を閉じた
        case cancelConfirmDismissed
        /// 登録完了の画面で閉じるボタンを押した
        case completionCloseTapped
        case errorDismissed

    }

    enum Message {

        case action(Action)
        case accountVerified(Result<Void, any Error>)
        case inviteFinished(Result<CohabitantInvitation, any Error>)
        case p2p(P2PSessionEvent)

    }

    /// この端末から招待リンクを作れるか
    public let isInvitationAvailable: Bool

    /// - Note: 登録の進み具合はStoreが持つため、読むたびに組み立てる
    public var state: State {
        var state = screenState
        state.registration = store?.state
        return state
    }

    private var screenState = State()
    private var store: CohabitantRegistrationStore?

    @ObservationIgnored private let account: Account
    @ObservationIgnored private let analyticsClient: AnalyticsClient
    @ObservationIgnored private let cohabitantInvitationClient: CohabitantInvitationClient
    @ObservationIgnored private let p2pSessionClient: P2PSessionClient
    @ObservationIgnored private let accountStore: AccountStore
    @ObservationIgnored private let sentInvitationStore: SentInvitationStore
    @ObservationIgnored private let tasks: TaskTracker
    @ObservationIgnored private var connection: (any P2PSessionConnection)?
    /// つながっている相手。つながった・切れたの出来事から組み立て、変わるたびに状態機械へ渡す
    @ObservationIgnored private var connectedPeers: Set<CohabitantRegistrationPeerID> = []

    /// - Parameter account: ログイン中のアカウント。ユーザー名を相手の一覧に出す
    public init(
        account: Account,
        dependencies: CohabitantRegistrationDependencies,
        tasks: TaskTracker = TaskTracker()
    ) {
        self.account = account
        isInvitationAvailable = dependencies.isInvitationAvailable
        analyticsClient = dependencies.analyticsClient
        cohabitantInvitationClient = dependencies.cohabitantInvitationClient
        p2pSessionClient = dependencies.p2pSessionClient
        accountStore = dependencies.accountStore
        sentInvitationStore = dependencies.sentInvitationStore
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

// MARK: - 状態の変更

private extension CohabitantRegistrationViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case .accountVerified(.success):
            screenState.isLoading = false
            startSession()

        case let .accountVerified(.failure(error)):
            screenState.isLoading = false
            screenState.error = DomainError.make(error)

        case let .inviteFinished(.success(invitation)):
            screenState.isLoading = false
            screenState.sharingInvitation = invitation
            analyticsClient.log(.cohabitantInvitation(.issued(screen: .cohabitantRegistration, isSuccess: true)))

        case let .inviteFinished(.failure(error)):
            screenState.isLoading = false
            screenState.error = DomainError.make(error)
            analyticsClient.log(.cohabitantInvitation(.issued(screen: .cohabitantRegistration, isSuccess: false)))

        case let .p2p(event):
            receive(event)
        }
    }

    func handle(_ action: Action) {
        switch action {
        case .appeared, .disappeared, .scanningAppeared, .scanningDisappeared:
            handleLifecycle(action)

        case .tick:
            store?.send(.tick)

        case let .membersConfirmed(isOK):
            store?.send(.userConfirmedMembers(isOK: isOK))

        case .registrationAlertDismissed:
            store?.send(.userDismissedAlert)

        case .inviteTapped, .shareSheetClosed, .shareSheetFinished:
            handleInvitationShare(action)

        case .closeTapped, .cancelConfirmed, .cancelConfirmDismissed, .completionCloseTapped, .errorDismissed:
            handleClose(action)
        }
    }

    /// 終了の確認・エラーを閉じる・画面を閉じる
    func handleClose(_ action: Action) {
        switch action {
        case .closeTapped:
            screenState.isPresentingCancelConfirm = true

        case .cancelConfirmed:
            screenState.isPresentingCancelConfirm = false
            close()

        case .cancelConfirmDismissed:
            screenState.isPresentingCancelConfirm = false

        case .completionCloseTapped:
            close()

        case .errorDismissed:
            screenState.error = nil
            // アカウントを確かめられないままでは登録を進められないため、画面ごと閉じる
            guard connection == nil else { return }
            close()

        default:
            assertionFailure("画面を閉じる操作ではない: \(action)")
        }
    }

    /// 画面の表示・非表示に合わせて、セッションを張る・止める、相手を探す・やめる
    func handleLifecycle(_ action: Action) {
        switch action {
        case .appeared:
            analyticsClient.log(.cohabitantRegistration(.started(method: .p2p)))
            guard connection == nil, !screenState.isLoading, !screenState.isFinished else { return }
            verifyAccount()

        case .disappeared:
            stopSession()

        case .scanningAppeared:
            connection?.startScan()

        case .scanningDisappeared:
            connection?.finishScan()

        default:
            assertionFailure("画面の表示・非表示の操作ではない: \(action)")
        }
    }

    /// リンクでの招待：発行・共有シート
    func handleInvitationShare(_ action: Action) {
        switch action {
        case .inviteTapped:
            guard isInvitationAvailable, !screenState.isLoading else { return }
            screenState.isLoading = true
            issueInvitation()

        case .shareSheetClosed:
            screenState.sharingInvitation = nil

        case let .shareSheetFinished(invitation, isCompleted):
            screenState.sharingInvitation = nil
            // キャンセルしたらP2P登録や再共有に進めるよう画面に留まる
            guard isCompleted else { return }
            saveSharedInvitationAndClose(invitation)

        default:
            assertionFailure("招待の共有の操作ではない: \(action)")
        }
    }

    /// Firestore上にアカウントがあることを確かめてからP2Pセッションを張る
    /// - Note: アカウントが無いままP2P登録を進めると、グループへの参加（`joincohabitant`）で
    ///         落ちるまで気づけないため、セッションを張る前にエラーとして閉じる
    func verifyAccount() {
        screenState.isLoading = true
        tasks.run { [accountStore] in
            let result: Result<Void, any Error>
            do {
                try await accountStore.reload()
                result = .success(())
            } catch {
                result = .failure(error)
            }
            self.update(.accountVerified(result))
        }
    }

    func startSession() {
        guard connection == nil, !screenState.isFinished else { return }
        let connection = p2pSessionClient.makeSession(account.userName) { [weak self] event in
            self?.update(.p2p(event))
        }
        self.connection = connection
        screenState.myPeerID = connection.myPeerID
        let store = CohabitantRegistrationStore(
            myPeerID: connection.myPeerID,
            messageSender: P2PRegistrationMessageSender(connection: connection),
            cohabitantInvitationClient: cohabitantInvitationClient,
            analyticsClient: analyticsClient,
            accountStore: accountStore,
            runTask: { [tasks] operation in tasks.run(operation) }
        )
        self.store = store
        store.send(.peersChanged(connectedPeers))
    }

    /// セッションを止めて、登録の進み具合も捨てる。また出したときは初めからやり直す
    func stopSession() {
        // 状態機械が閉じることを決めていたら、進み具合を捨てた後も閉じたままにする
        if store?.state.isDismissRequested == true {
            screenState.isClosed = true
        }
        connection?.stop()
        connection = nil
        store = nil
        screenState.myPeerID = nil
        connectedPeers = []
    }

    func receive(_ event: P2PSessionEvent) {
        guard let store else { return }
        switch event {
        case let .connected(peerID):
            connectedPeers.insert(peerID)
            store.send(.peersChanged(connectedPeers))

        case let .disconnected(peerID):
            connectedPeers.remove(peerID)
            store.send(.peersChanged(connectedPeers))

        case let .received(data, sender):
            // 相手のアプリのバージョンが違うと解読できないことがあるため、落とさずに捨てる
            guard let message = CohabitantRegistrationMessage(data) else { return }
            store.send(.received(message, from: sender))
        }
    }

    /// 発行時点ではグループは作られない。相手が参加した時点でサーバー側がグループを作り、
    /// 自分のAccountが更新されるのを`AccountStore`の購読で受け取る
    func issueInvitation() {
        tasks.run { [cohabitantInvitationClient] in
            let result: Result<CohabitantInvitation, any Error>
            do {
                result = try await .success(cohabitantInvitationClient.issue())
            } catch {
                result = .failure(error)
            }
            self.update(.inviteFinished(result))
        }
    }

    /// 相手に共有できたら、この画面ですることは無くなるので登録画面ごと閉じる。
    /// 相手の参加は`AccountStore`の購読で受け取り、ホーム画面側が参加済みの表示に切り替わる
    func saveSharedInvitationAndClose(_ invitation: CohabitantInvitation) {
        tasks.run { [sentInvitationStore, account] in
            // 未参加ホームで「参加を待っています」を出せるよう、閉じる前に送った招待を記録する
            await sentInvitationStore.save(invitation, accountId: account.id)
            self.close()
        }
    }

    func close() {
        screenState.isClosed = true
        stopSession()
    }

}
