//
//  CohabitantRegistrationSnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// P2Pで登録する画面を開く元の画面
public struct CohabitantRegistrationHostSnapshot: Codable, Equatable, Sendable {

    /// 本人のアカウントのグループのID。まだどのグループにも入っていなければ`nil`
    public var cohabitantId: String?
    /// 相手の端末の登録の段階（`scanning`・`processing`・`completed`）
    public var partnerPhase: String

    public init(cohabitantId: String? = nil, partnerPhase: String = "scanning") {
        self.cohabitantId = cohabitantId
        self.partnerPhase = partnerPhase
    }

    @MainActor
    init(_ host: any CohabitantRegistrationHosting) {
        self.init(
            cohabitantId: host.accountStore.account?.cohabitantId,
            partnerPhase: CohabitantRegistrationSnapshot.phaseName(host.partnerState.phase)
        )
    }

}

/// 近くの相手とP2Pで登録する画面
public struct CohabitantRegistrationSnapshot: Codable, Equatable, Sendable {

    /// 全画面の通信中の表示を出しているか（入口のアカウントの確認・招待の発行）
    public var isLoading: Bool
    /// 登録の段階。`scanning`（相手を探している）・`processing`（登録処理中）・`completed`。セッションを張る前は`nil`
    public var phase: String?
    /// 登録処理中の自分の役割。`lead`（招待を発行して配る）・`follower`（受け取って参加する）
    public var role: String?
    /// つながっている相手の名前（ピアIDの表示名）
    public var connectedPeers: [String]
    /// 自分が「登録を開始する」で確定したか（`scanning`のとき）
    public var isConfirmed: Bool
    /// 登録を開始して待っている相手（`scanning`のとき）
    public var confirmedPeers: [String]
    /// 登録のアラート。`rejectedByPeer`・`sendFailed`・`connectionError`・`registrationFailed`・`outdatedPeer`
    public var alert: String?
    /// 共有シートで共有している招待のトークン。出していなければ`nil`
    public var sharingInvitationToken: String?
    /// `DomainError`の名前
    public var error: String?
    /// 登録を終了するかの確認を出しているか
    public var isPresentingCancelConfirm: Bool

    public init(
        isLoading: Bool = false,
        phase: String? = "scanning",
        role: String? = nil,
        connectedPeers: [String] = [],
        isConfirmed: Bool = false,
        confirmedPeers: [String] = [],
        alert: String? = nil,
        sharingInvitationToken: String? = nil,
        error: String? = nil,
        isPresentingCancelConfirm: Bool = false
    ) {
        self.isLoading = isLoading
        self.phase = phase
        self.role = role
        self.connectedPeers = connectedPeers
        self.isConfirmed = isConfirmed
        self.confirmedPeers = confirmedPeers
        self.alert = alert
        self.sharingInvitationToken = sharingInvitationToken
        self.error = error
        self.isPresentingCancelConfirm = isPresentingCancelConfirm
    }

    @MainActor
    init(_ viewModel: CohabitantRegistrationViewModel) {
        let state = viewModel.state
        let registration = state.registration
        var role: String?
        var isConfirmed = false
        var confirmedPeers: [String] = []
        switch registration?.phase {
        case let .scanning(scanning):
            isConfirmed = scanning.isConfirmed
            confirmedPeers = scanning.confirmedPeers.map(\.displayName).sorted()

        case let .processing(processing):
            role = processing.isLead ? "lead" : "follower"

        case .completed, nil:
            break
        }
        self.init(
            isLoading: state.isLoading,
            phase: registration.map { Self.phaseName($0.phase) },
            role: role,
            connectedPeers: (registration?.connectedPeers ?? []).map(\.displayName).sorted(),
            isConfirmed: isConfirmed,
            confirmedPeers: confirmedPeers,
            alert: registration?.alert.map(Self.alertName),
            sharingInvitationToken: state.sharingInvitation?.token,
            error: state.error.map(SnapshotName.error),
            isPresentingCancelConfirm: state.isPresentingCancelConfirm
        )
    }

    static func phaseName(_ phase: CohabitantRegistrationState.Phase) -> String {
        switch phase {
        case .scanning:
            "scanning"

        case .processing:
            "processing"

        case .completed:
            "completed"
        }
    }

    static func alertName(_ alert: CohabitantRegistrationState.Alert) -> String {
        switch alert {
        case .rejectedByPeer:
            "rejectedByPeer"

        case .sendFailed:
            "sendFailed"

        case .connectionError:
            "connectionError"

        case .registrationFailed:
            "registrationFailed"

        case .outdatedPeer:
            "outdatedPeer"
        }
    }

}
