//
//  PartnerRegistrationTestSupport.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain

/// 登録したばかりの自分のアカウント
let partnerRegistrationAccount = Account(id: "accountId", userName: "たろう", cohabitantId: nil)

/// 共有を完了した招待として端末に保存するもの
let partnerRegistrationSavedInvitation = SentCohabitantInvitation(
    accountId: "accountId",
    token: "issuedToken",
    expiresAt: onboardingInvitationExpiresAt
)

@MainActor
func makePartnerRegistrationSUT(
    _ fixture: OnboardingViewModelFixture,
    nexts: TestBox<[Bool]>
) -> PartnerRegistrationViewModel {
    PartnerRegistrationViewModel(
        account: partnerRegistrationAccount,
        dependencies: fixture.dependencies,
        tasks: fixture.tasks,
        onNext: { nexts.value.append($0) }
    )
}

/// パートナー登録の画面の状態と、次へ進んだか・送ったイベント・保存した招待
struct PartnerRegistrationResult: Equatable {

    let state: PartnerRegistrationViewModel.State
    let pendingInvitationToken: String?
    /// 次へ進んだときの、パートナー登録で行動したか
    let nexts: [Bool]
    let events: [AnalyticsEvent]
    let savedInvitations: [SentCohabitantInvitation]

    init(
        state: PartnerRegistrationViewModel.State,
        pendingInvitationToken: String? = nil,
        nexts: [Bool] = [],
        events: [AnalyticsEvent] = [],
        savedInvitations: [SentCohabitantInvitation] = []
    ) {
        self.state = state
        self.pendingInvitationToken = pendingInvitationToken
        self.nexts = nexts
        self.events = events
        self.savedInvitations = savedInvitations
    }

}

extension PartnerRegistrationResult {

    @MainActor
    init(_ fixture: OnboardingViewModelFixture, sut: PartnerRegistrationViewModel, nexts: TestBox<[Bool]>) {
        self.init(
            state: sut.state,
            pendingInvitationToken: sut.pendingInvitationToken,
            nexts: nexts.value,
            events: fixture.events,
            savedInvitations: fixture.savedInvitations.value
        )
    }

}
