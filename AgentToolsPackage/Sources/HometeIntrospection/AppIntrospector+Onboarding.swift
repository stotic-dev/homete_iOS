//
//  AppIntrospector+Onboarding.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// オンボーディングの操作
///
/// OSの共有シートは出さず、閉じたときの結果を`finishShare`の`result`で渡す。
/// 参加確認・P2Pでの登録・Paywallは別のFeatureの画面なので、閉じる操作だけの代役を置く。
/// 参加確認・P2Pでの登録の代役は、`result`で参加した（登録した）ことにすると、グループに参加したアカウントにする
extension AppIntrospector {

    static let onboardingActionNames: Set<String> = [
        "register", "invite", "finishShare", "sentInvitation", "nextAfterShare", "nearby",
        "closeCohabitantRegistration", "invited", "closeCohabitantJoin", "later",
        "showPaywall", "closePaywall", "skipPremium", "enableNotification", "skipNotification",
    ]

    /// 参加確認・P2Pでの登録の代役で、参加した（登録した）ときに入るグループのID
    nonisolated public static let joinedCohabitantId = "fixture-cohabitant-id"

    func onboardingSnapshot(_ session: OnboardingSession, actions: [ActionDescriptor]) -> AppSnapshot {
        var snapshot = AppSnapshot(
            currentScreen: currentScreen,
            availableActions: actions,
            auth: AuthSnapshot(session.accountAuthStore),
            onboarding: OnboardingSnapshot(session)
        )
        switch session.flow.content {
        case let .registration(registration):
            snapshot.onboardingRegistration = .init(isLoading: registration.state.isLoading)

        case let .partnerRegistration(partnerRegistration):
            snapshot.partnerRegistration = PartnerRegistrationSnapshot(partnerRegistration)

        case let .accountLink(accountLink):
            snapshot.accountLink = AccountLinkSnapshot(accountLink)

        case let .premiumIntroduction(premiumIntroduction):
            snapshot.premiumIntroduction = .init(isPresentingPaywall: premiumIntroduction.state.isPresentingPaywall)

        case let .notificationPermission(notification):
            snapshot.onboardingNotification = .init(isProcessing: notification.state.isProcessing)

        case nil:
            break
        }
        return snapshot
    }

    func onboardingScreen(_ session: OnboardingSession) -> ScreenName {
        switch session.flow.content {
        case .registration, nil:
            return .onboardingRegistration

        case let .partnerRegistration(partnerRegistration):
            let state = partnerRegistration.state
            if state.sharingInvitation != nil {
                return .onboardingShareSheet
            }
            if state.isPresentingCohabitantRegistration {
                return .onboardingCohabitantRegistration
            }
            if partnerRegistration.pendingInvitationToken != nil {
                return .onboardingCohabitantJoin
            }
            return .partnerRegistration

        case .accountLink:
            return .accountLink

        case let .premiumIntroduction(premiumIntroduction):
            return premiumIntroduction.state.isPresentingPaywall ? .onboardingPaywall : .premiumIntroduction

        case .notificationPermission:
            return .onboardingNotificationPermission
        }
    }

    /// 全ステップを終えたら何も操作できない（iOSではRootViewがホームへ差し替える）
    func onboardingActions(_ session: OnboardingSession) -> [AvailableAction] {
        guard session.finished == nil else { return [] }
        switch session.flow.content {
        case let .registration(registration):
            return registrationActions(registration)

        case let .partnerRegistration(partnerRegistration):
            return partnerRegistrationActions(partnerRegistration, accountStore: session.accountStore)

        case let .accountLink(accountLink):
            return accountLinkActions(accountLink)

        case let .premiumIntroduction(premiumIntroduction):
            return premiumIntroductionActions(premiumIntroduction)

        case let .notificationPermission(notification):
            return notificationActions(notification)

        case nil:
            return []
        }
    }

}

private extension AppIntrospector {

    /// 登録できないニックネーム（空・長すぎる）では、iOSのボタンが押せないので受け付けない
    func registrationActions(_ registration: RegistrationAccountViewModel) -> [AvailableAction] {
        guard !registration.state.isLoading else { return [] }
        return [
            AvailableAction(
                "register",
                summary: "ニックネームを入力して「次へ」を押す（name）",
                arguments: ["name"]
            ) { arguments throws(IntrospectionError) in
                let userName = UserName(value: arguments["name", default: ""])
                guard userName.canRegistration else {
                    throw IntrospectionError(code: .invalidArguments, message: "name \(userName.value) は登録できません")
                }
                registration.send(.registerTapped(userName))
            },
        ]
    }

    func partnerRegistrationActions(
        _ partnerRegistration: PartnerRegistrationViewModel,
        accountStore: AccountStore
    ) -> [AvailableAction] {
        let state = partnerRegistration.state
        if state.isLoading {
            return []
        }
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    partnerRegistration.send(.errorDismissed)
                },
            ]
        }
        if let invitation = state.sharingInvitation {
            return [shareSheetAction(partnerRegistration, invitation: invitation)]
        }
        if state.isPresentingCohabitantRegistration {
            return [cohabitantRegistrationAction(partnerRegistration, accountStore: accountStore)]
        }
        if partnerRegistration.pendingInvitationToken != nil {
            return [cohabitantJoinAction(partnerRegistration, accountStore: accountStore)]
        }
        return partnerRegistrationChoices(partnerRegistration)
    }

    func partnerRegistrationChoices(_ partnerRegistration: PartnerRegistrationViewModel) -> [AvailableAction] {
        let state = partnerRegistration.state
        var actions: [AvailableAction] = []
        if partnerRegistration.isInvitationAvailable {
            actions.append(AvailableAction("invite", summary: "「招待リンクを送る」を押す（招待を発行して共有シートを出す）") { _ in
                partnerRegistration.send(.inviteTapped)
            })
            if state.unconfirmedInvitation != nil {
                actions.append(AvailableAction("sentInvitation", summary: "送れたかの確認で「送った」を押す") { _ in
                    partnerRegistration.send(.sentInvitationTapped)
                })
            } else if state.hasSharedInvitation {
                actions.append(AvailableAction("nextAfterShare", summary: "送ったことを伝える表示の「次へ」を押す") { _ in
                    partnerRegistration.send(.nextAfterShareTapped)
                })
            }
        }
        actions += [
            AvailableAction("nearby", summary: "「パートナーが隣にいる」を押す（P2Pでの登録画面を出す）") { _ in
                partnerRegistration.send(.nearbyTapped)
            },
            AvailableAction("invited", summary: "「招待リンクを受け取った」を押す（クリップボードの招待リンクを読む）") { _ in
                partnerRegistration.send(.invitedTapped)
            },
            AvailableAction("later", summary: "「あとで登録する」を押す") { _ in
                partnerRegistration.send(.laterTapped)
            },
        ]
        return actions
    }

    func shareSheetAction(
        _ partnerRegistration: PartnerRegistrationViewModel,
        invitation: CohabitantInvitation
    ) -> AvailableAction {
        AvailableAction(
            "finishShare",
            summary: "共有シートを閉じる（result: completed（共有を完了した）・canceled（完了したと分からない））",
            arguments: ["result"]
        ) { arguments throws(IntrospectionError) in
            let isCompleted = try Self.flag(arguments, key: "result", yes: "completed", no: "canceled")
            partnerRegistration.send(.shareSheetClosed)
            partnerRegistration.send(.shareSheetFinished(invitation, isCompleted: isCompleted))
        }
    }

    func cohabitantRegistrationAction(
        _ partnerRegistration: PartnerRegistrationViewModel,
        accountStore: AccountStore
    ) -> AvailableAction {
        AvailableAction(
            "closeCohabitantRegistration",
            summary: "P2Pでの登録画面（代役）を閉じる（result: registered（登録した）・canceled）",
            arguments: ["result"]
        ) { arguments throws(IntrospectionError) in
            if try Self.flag(arguments, key: "result", yes: "registered", no: "canceled") {
                accountStore.applyCohabitantId(Self.joinedCohabitantId)
            }
            partnerRegistration.send(.cohabitantRegistrationClosed)
            partnerRegistration.send(.cohabitantRegistrationDismissed)
        }
    }

    func cohabitantJoinAction(
        _ partnerRegistration: PartnerRegistrationViewModel,
        accountStore: AccountStore
    ) -> AvailableAction {
        AvailableAction(
            "closeCohabitantJoin",
            summary: "招待への参加確認（代役）を閉じる（result: joined（参加した）・declined（断った））",
            arguments: ["result"]
        ) { arguments throws(IntrospectionError) in
            if try Self.flag(arguments, key: "result", yes: "joined", no: "declined") {
                accountStore.applyCohabitantId(Self.joinedCohabitantId)
            }
            partnerRegistration.send(.cohabitantJoinClosed)
            partnerRegistration.send(.cohabitantJoinDismissed)
        }
    }

    func premiumIntroductionActions(_ premiumIntroduction: PremiumIntroductionViewModel) -> [AvailableAction] {
        if premiumIntroduction.state.isPresentingPaywall {
            return [
                AvailableAction("closePaywall", summary: "Paywall（代役）を閉じる。購入したかに関わらず次へ進む") { _ in
                    premiumIntroduction.send(.paywallClosed)
                    premiumIntroduction.send(.paywallDismissed)
                },
            ]
        }
        return [
            AvailableAction("showPaywall", summary: "「プランを見る」を押す（Paywallを出す）") { _ in
                premiumIntroduction.send(.showPaywallTapped)
            },
            AvailableAction("skipPremium", summary: "「あとで」を押す") { _ in
                premiumIntroduction.send(.skipTapped)
            },
        ]
    }

    /// OSの許可のダイアログは出さず、シナリオで決めた結果を返す
    func notificationActions(_ notification: OnboardingNotificationGuideViewModel) -> [AvailableAction] {
        guard !notification.state.isProcessing else { return [] }
        return [
            AvailableAction("enableNotification", summary: "「通知をオンにする」を押す（権限をリクエストする）") { _ in
                notification.send(.enableTapped)
            },
            AvailableAction("skipNotification", summary: "「あとで」を押す") { _ in
                notification.send(.skipTapped)
            },
        ]
    }

    static func flag(
        _ arguments: [String: String],
        key: String,
        yes: String,
        no: String
    ) throws(IntrospectionError) -> Bool {
        switch arguments[key, default: ""] {
        case yes:
            return true

        case no:
            return false

        case let value:
            throw IntrospectionError(code: .invalidArguments, message: "\(key) \(value) は渡せません（\(yes)・\(no)）")
        }
    }

}
