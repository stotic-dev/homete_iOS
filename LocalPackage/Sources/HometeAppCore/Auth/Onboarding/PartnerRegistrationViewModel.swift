//
//  PartnerRegistrationViewModel.swift
//  LocalPackage
//

import HometeDomain
import Observation

/// オンボーディングでパートナーを登録する画面の状態と、招待の発行・共有・クリップボードの読み取り
///
/// iOSの`PartnerRegistrationScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// 共有シートはiOSの画面が出し、閉じたときの結果だけをここで受け取る。参加確認・P2Pでの登録は別のFeatureの画面で、
/// 出しているかと、閉じた後に次へ進むかだけをここで扱う。
/// 招待リンクから来た人（未処理の招待トークンがある人）には、選択肢を出さずに参加確認を出す（`pendingInvitationToken`）
@MainActor
@Observable
public final class PartnerRegistrationViewModel {

    public struct State: Equatable, Sendable {

        /// 全画面の通信中の表示を出しているか
        public var isLoading: Bool
        /// 出しているエラー。閉じたらnilに戻す
        public var error: DomainError?
        /// クリップボードに招待リンクが見つからなかったか
        public var isInvitationNotFound: Bool
        /// 共有シートで共有している招待。出していなければnil
        public var sharingInvitation: CohabitantInvitation?
        /// 共有シートを閉じたが、共有を完了したと分からなかった招待
        /// - Note: 共有先のアプリによっては、送っても完了と伝えてこない。送った人が自分で次へ進めるよう、閉じた後も持っておく
        public var unconfirmedInvitation: CohabitantInvitation?
        /// 招待リンクの共有を完了したか
        /// - Note: 送った直後に画面が切り替わると何が起きたか分からないため、自動では次へ進めず、送ったことを伝えてボタンで進めてもらう
        public var hasSharedInvitation: Bool
        /// P2Pでの登録画面を全画面で出しているか
        public var isPresentingCohabitantRegistration: Bool

        public init(
            isLoading: Bool = false,
            error: DomainError? = nil,
            isInvitationNotFound: Bool = false,
            sharingInvitation: CohabitantInvitation? = nil,
            unconfirmedInvitation: CohabitantInvitation? = nil,
            hasSharedInvitation: Bool = false,
            isPresentingCohabitantRegistration: Bool = false
        ) {
            self.isLoading = isLoading
            self.error = error
            self.isInvitationNotFound = isInvitationNotFound
            self.sharingInvitation = sharingInvitation
            self.unconfirmedInvitation = unconfirmedInvitation
            self.hasSharedInvitation = hasSharedInvitation
            self.isPresentingCohabitantRegistration = isPresentingCohabitantRegistration
        }

    }

    public enum Action: Equatable, Sendable {

        /// 「リンクで招待」を押した。招待を発行して共有シートを出す
        case inviteTapped
        /// 共有シートが閉じ始めた
        case shareSheetClosed
        /// 共有シートが閉じ終わった
        /// - Parameter isCompleted: 共有を完了したと共有先が伝えてきたか
        case shareSheetFinished(CohabitantInvitation, isCompleted: Bool)
        /// 共有を完了したと分からなかったときに「送った」を押した
        case sentInvitationTapped
        /// 共有を完了した後の「次へ」を押した
        case nextAfterShareTapped
        /// 「近くの相手と登録」を押した。P2Pでの登録画面を出す
        case nearbyTapped
        /// P2Pでの登録画面が閉じ始めた
        case cohabitantRegistrationClosed
        /// P2Pでの登録画面が閉じ終わった
        case cohabitantRegistrationDismissed
        /// 「招待された」を押した。クリップボードの招待リンクを読み取る
        case invitedTapped
        /// 参加確認が閉じ始めた。未処理の招待トークンを破棄して、同じ招待で出し直さないようにする
        case cohabitantJoinClosed
        /// 参加確認が閉じ終わった
        case cohabitantJoinDismissed
        /// 「あとで」を押した
        case laterTapped
        case errorDismissed

    }

    enum Message {

        case action(Action)
        case inviteFinished(Result<CohabitantInvitation, any Error>)
        case invitationRead

    }

    public private(set) var state = State()

    /// この端末から招待リンクを作れるか
    public let isInvitationAvailable: Bool
    /// 登録したばかりの自分のアカウント
    public let account: Account

    @ObservationIgnored private let analyticsClient: AnalyticsClient
    @ObservationIgnored private let cohabitantInvitationClient: CohabitantInvitationClient
    @ObservationIgnored private let accountStore: AccountStore
    @ObservationIgnored private let pendingInvitationStore: PendingInvitationStore
    @ObservationIgnored private let sentInvitationStore: SentInvitationStore
    @ObservationIgnored private let pasteboardInvitationStore: PasteboardInvitationStore
    @ObservationIgnored private let tasks: TaskTracker
    /// P2Pでの登録画面を開いたときに送ってあった招待。登録画面の中から招待を送ったかを見分けるために使う
    @ObservationIgnored private var sentInvitationTokenBeforeRegistration: String?
    @ObservationIgnored private var onNext: (@MainActor (_ hasRegisteredPartner: Bool) -> Void)?

    /// - Parameters:
    ///   - account: 登録したばかりの自分のアカウント
    ///   - onNext: パートナー登録を終えたとき。招待の共有・P2Pでの登録・招待への参加のどれかを終えたなら`true`、「あとで」なら`false`
    public init(
        account: Account,
        dependencies: OnboardingDependencies,
        tasks: TaskTracker = TaskTracker(),
        onNext: @escaping @MainActor (_ hasRegisteredPartner: Bool) -> Void
    ) {
        self.account = account
        isInvitationAvailable = dependencies.isInvitationAvailable
        analyticsClient = dependencies.analyticsClient
        cohabitantInvitationClient = dependencies.cohabitantInvitationClient
        accountStore = dependencies.accountStore
        pendingInvitationStore = dependencies.pendingInvitationStore
        sentInvitationStore = dependencies.sentInvitationStore
        pasteboardInvitationStore = PasteboardInvitationStore(
            pasteboardClient: dependencies.pasteboardClient,
            analyticsClient: dependencies.analyticsClient,
            pendingInvitationStore: dependencies.pendingInvitationStore
        )
        self.tasks = tasks
        self.onNext = onNext
    }

    /// 参加確認を出している招待のトークン。招待リンクから来た人と、この画面にいる間にリンクを開いた人に出す
    public var pendingInvitationToken: String? {
        pendingInvitationStore.pendingToken
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

// MARK: - 状態の変更

private extension PartnerRegistrationViewModel {

    var hasJoinedCohabitant: Bool {
        accountStore.account?.cohabitantId != nil
    }

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .inviteFinished(.success(invitation)):
            state.isLoading = false
            state.sharingInvitation = invitation
            analyticsClient.log(.cohabitantInvitation(.issued(screen: .onboarding, isSuccess: true)))

        case let .inviteFinished(.failure(error)):
            state.isLoading = false
            state.error = DomainError.make(error)
            analyticsClient.log(.cohabitantInvitation(.issued(screen: .onboarding, isSuccess: false)))

        case .invitationRead:
            state.isInvitationNotFound = pasteboardInvitationStore.state == .notFound
        }
    }

    func handle(_ action: Action) {
        switch action {
        case .inviteTapped, .shareSheetClosed, .shareSheetFinished, .sentInvitationTapped, .nextAfterShareTapped:
            handleInvitationShare(action)

        case .nearbyTapped, .cohabitantRegistrationClosed, .cohabitantRegistrationDismissed:
            handleCohabitantRegistration(action)

        case .invitedTapped:
            analyticsClient.log(.onboarding(.partnerRegistrationSelected(.invited)))
            readInvitation()

        case .cohabitantJoinClosed:
            pendingInvitationStore.clear()

        case .cohabitantJoinDismissed:
            // 参加したら次へ進む。断ったら選択肢に戻る
            guard hasJoinedCohabitant else { return }
            next(hasRegisteredPartner: true)

        case .laterTapped:
            analyticsClient.log(.onboarding(.partnerRegistrationSelected(.later)))
            next(hasRegisteredPartner: false)

        case .errorDismissed:
            state.error = nil
        }
    }

    /// リンクでの招待：発行・共有シート・送ったかの確認
    func handleInvitationShare(_ action: Action) {
        switch action {
        case .inviteTapped:
            guard !state.isLoading else { return }
            analyticsClient.log(.onboarding(.partnerRegistrationSelected(.invite)))
            state.isLoading = true
            issueInvitation()

        case .shareSheetClosed:
            state.sharingInvitation = nil

        case let .shareSheetFinished(invitation, isCompleted):
            state.sharingInvitation = nil
            // キャンセルしたら、送れたかを尋ねる
            guard isCompleted else {
                state.unconfirmedInvitation = invitation
                state.hasSharedInvitation = false
                return
            }
            saveSharedInvitation(invitation)

        case .sentInvitationTapped:
            guard let invitation = state.unconfirmedInvitation else { return }
            saveSharedInvitation(invitation)
            next(hasRegisteredPartner: true)

        case .nextAfterShareTapped:
            next(hasRegisteredPartner: true)

        default:
            assertionFailure("招待の共有の操作ではない: \(action)")
        }
    }

    /// P2Pでの登録画面を出す・閉じる
    func handleCohabitantRegistration(_ action: Action) {
        switch action {
        case .nearbyTapped:
            analyticsClient.log(.onboarding(.partnerRegistrationSelected(.nearby)))
            sentInvitationTokenBeforeRegistration = sentInvitationStore.sentInvitation?.token
            state.isPresentingCohabitantRegistration = true

        case .cohabitantRegistrationClosed:
            state.isPresentingCohabitantRegistration = false

        case .cohabitantRegistrationDismissed:
            state.isPresentingCohabitantRegistration = false
            // 登録を終えて閉じたら次へ進む。途中で閉じたら選択肢に戻る。
            // 登録画面の中の「リンクで招待」から招待を送った場合も、招待を送ったものとして次へ進む
            let hasSentInvitation = sentInvitationStore.sentInvitation?.token != sentInvitationTokenBeforeRegistration
            guard hasJoinedCohabitant || hasSentInvitation else { return }
            next(hasRegisteredPartner: true)

        default:
            assertionFailure("P2Pでの登録の操作ではない: \(action)")
        }
    }

    /// 発行時点ではグループは作られない。相手が参加した時点でサーバー側がグループを作る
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

    /// 共有を完了したら、送ったことを伝えて「次へ」を出す。相手の参加は待たない
    func saveSharedInvitation(_ invitation: CohabitantInvitation) {
        state.unconfirmedInvitation = nil
        state.hasSharedInvitation = true
        tasks.run { [sentInvitationStore, account] in
            await sentInvitationStore.save(invitation, accountId: account.id)
        }
    }

    /// 見つかれば未処理の招待トークンが入り、参加確認が出る
    func readInvitation() {
        tasks.run { [pasteboardInvitationStore] in
            await pasteboardInvitationStore.readInvitation()
            self.update(.invitationRead)
        }
    }

    /// 次のステップへ進んだら、この画面には戻らない
    func next(hasRegisteredPartner: Bool) {
        let onNext = onNext
        self.onNext = nil
        onNext?(hasRegisteredPartner)
    }

}
