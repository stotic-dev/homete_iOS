//
//  OnboardingSnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// オンボーディングの流れ
public struct OnboardingSnapshot: Codable, Equatable, Sendable {

    /// 今案内しているステップ（`registration`・`partnerRegistration`・`accountLink`・`notificationPermission`・`premiumIntroduction`）
    public var step: String
    /// 案内するステップの並び。進捗の分母になる
    public var steps: [String]
    /// 登録したアカウントのID。ニックネームを登録するまではnil
    public var registeredAccountId: String?
    /// 全ステップを終えて入るログイン状態。終えていなければnil
    public var finished: OnboardingFinishSnapshot?

    public init(
        step: String,
        steps: [String],
        registeredAccountId: String? = nil,
        finished: OnboardingFinishSnapshot? = nil
    ) {
        self.step = step
        self.steps = steps
        self.registeredAccountId = registeredAccountId
        self.finished = finished
    }

    @MainActor
    init(_ session: OnboardingSession) {
        let state = session.flow.state
        self.init(
            step: Self.name(state.step),
            steps: state.steps.map(Self.name),
            registeredAccountId: session.flow.registeredAccount?.id,
            finished: session.finished.map(OnboardingFinishSnapshot.init)
        )
    }

    static func name(_ step: OnboardingStep) -> String {
        switch step {
        case .registration: "registration"
        case .partnerRegistration: "partnerRegistration"
        case .accountLink: "accountLink"
        case .notificationPermission: "notificationPermission"
        case .premiumIntroduction: "premiumIntroduction"
        }
    }

}

/// 全ステップを終えて入るログイン状態（`LoginContext`）
public struct OnboardingFinishSnapshot: Codable, Equatable, Sendable {

    public var accountId: String
    /// 参加したグループのID。参加していなければnil
    public var cohabitantId: String?
    public var isAnonymous: Bool

    public init(accountId: String, isAnonymous: Bool, cohabitantId: String? = nil) {
        self.accountId = accountId
        self.cohabitantId = cohabitantId
        self.isAnonymous = isAnonymous
    }

    init(_ context: LoginContext) {
        self.init(
            accountId: context.account.id,
            isAnonymous: context.isAnonymous,
            cohabitantId: context.account.cohabitantId
        )
    }

}

/// ニックネームの登録
public struct OnboardingRegistrationSnapshot: Codable, Equatable, Sendable {

    public var isLoading: Bool

    public init(isLoading: Bool = false) {
        self.isLoading = isLoading
    }

}

/// パートナー登録
public struct PartnerRegistrationSnapshot: Codable, Equatable, Sendable {

    /// 招待リンクの共有の状態（`notShared`・`unconfirmed`（送れたかを尋ねている）・`shared`）
    public var shareState: String
    /// 共有シートで共有している招待のトークン。出していなければnil
    public var sharingInvitationToken: String?
    /// 参加確認を出している招待のトークン。出していなければnil
    public var pendingInvitationToken: String?
    /// クリップボードに招待リンクが見つからなかったか
    public var isInvitationNotFound: Bool
    /// P2Pでの登録画面を出しているか
    public var isPresentingCohabitantRegistration: Bool
    public var isLoading: Bool
    /// `DomainError`の名前
    public var error: String?

    public init(
        shareState: String = "notShared",
        sharingInvitationToken: String? = nil,
        pendingInvitationToken: String? = nil,
        isInvitationNotFound: Bool = false,
        isPresentingCohabitantRegistration: Bool = false,
        isLoading: Bool = false,
        error: String? = nil
    ) {
        self.shareState = shareState
        self.sharingInvitationToken = sharingInvitationToken
        self.pendingInvitationToken = pendingInvitationToken
        self.isInvitationNotFound = isInvitationNotFound
        self.isPresentingCohabitantRegistration = isPresentingCohabitantRegistration
        self.isLoading = isLoading
        self.error = error
    }

    @MainActor
    init(_ viewModel: PartnerRegistrationViewModel) {
        let state = viewModel.state
        let shareState = if state.unconfirmedInvitation != nil {
            "unconfirmed"
        } else if state.hasSharedInvitation {
            "shared"
        } else {
            "notShared"
        }
        self.init(
            shareState: shareState,
            sharingInvitationToken: state.sharingInvitation?.token,
            pendingInvitationToken: viewModel.pendingInvitationToken,
            isInvitationNotFound: state.isInvitationNotFound,
            isPresentingCohabitantRegistration: state.isPresentingCohabitantRegistration,
            isLoading: state.isLoading,
            error: state.error.map(SnapshotName.error)
        )
    }

}

/// プレミアムプランの特典の説明
public struct PremiumIntroductionSnapshot: Codable, Equatable, Sendable {

    /// Paywall（代役）を出しているか
    public var isPresentingPaywall: Bool

    public init(isPresentingPaywall: Bool = false) {
        self.isPresentingPaywall = isPresentingPaywall
    }

}

/// プッシュ通知の案内
public struct OnboardingNotificationSnapshot: Codable, Equatable, Sendable {

    /// 権限のリクエスト・スキップの記録の途中か
    public var isProcessing: Bool

    public init(isProcessing: Bool = false) {
        self.isProcessing = isProcessing
    }

}
