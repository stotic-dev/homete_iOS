//
//  AppIntrospector+CohabitantRegistration.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

// MARK: - 近くの相手とP2Pで登録する画面

extension AppIntrospector {

    static let cohabitantRegistrationActionNames: Set<String> = [
        "openRegistration", "tick", "startRegistration", "cancelStartRegistration", "invite", "finishShare",
        "closeAlert", "close", "confirmClose", "continueRegistration", "finish", "dismissError",
    ]

    func cohabitantRegistrationScreen(_ host: any CohabitantRegistrationHosting) -> ScreenName {
        guard let registration = host.registration else { return .cohabitantRegistrationHost }
        return registration.state.sharingInvitation == nil ? .cohabitantRegistration : .cohabitantRegistrationShareSheet
    }

    func cohabitantRegistrationSnapshot(
        _ host: any CohabitantRegistrationHosting,
        actions: [ActionDescriptor]
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: cohabitantRegistrationScreen(host),
            availableActions: actions,
            cohabitantRegistrationHost: CohabitantRegistrationHostSnapshot(host),
            cohabitantRegistration: host.registration.map(CohabitantRegistrationSnapshot.init)
        )
    }

    /// iOSでは全画面で出すので、下へスワイプして閉じる操作は並べない。
    /// 通信中の表示を出している間は何も押せない。アラート・確認・共有シートを出している間は、それを閉じる操作だけを並べる
    func cohabitantRegistrationActions(_ host: any CohabitantRegistrationHosting) -> [AvailableAction] {
        guard let registration = host.registration else {
            return [
                AvailableAction("openRegistration", summary: "「近くの相手と登録」を押す（P2Pで登録する画面を出す）") { _ in
                    host.openRegistration()
                },
            ]
        }
        let state = registration.state
        if state.isLoading {
            return []
        }
        let modalActions = cohabitantRegistrationModalActions(registration)
        if !modalActions.isEmpty {
            return modalActions
        }
        guard let phase = state.registration?.phase else {
            return [closeRegistrationAction(registration)]
        }
        let tick = AvailableAction("tick", summary: "1秒進める（画面のTimerが役割の通知を送り直す。相手の端末も送り直す）") { _ in
            host.tick()
        }
        switch phase {
        case let .scanning(scanning):
            return scanningActions(registration, scanning: scanning) + [tick, closeRegistrationAction(registration)]

        case .processing:
            return [tick, closeRegistrationAction(registration)]

        case .completed:
            // 完了の画面はナビゲーションバーを隠すので、閉じるボタンは無い
            return [
                AvailableAction("finish", summary: "登録完了の画面のボタンを押す（画面を閉じる）") { _ in
                    registration.send(.completionCloseTapped)
                },
            ]
        }
    }

}

private extension AppIntrospector {

    /// エラー・登録のアラート・終了の確認・共有シートを出しているときの操作。どれも出していなければ空
    func cohabitantRegistrationModalActions(_ registration: CohabitantRegistrationViewModel) -> [AvailableAction] {
        let state = registration.state
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    registration.send(.errorDismissed)
                },
            ]
        }
        if state.registration?.alert != nil {
            return [
                AvailableAction("closeAlert", summary: "登録のアラートの「OK」を押す") { _ in
                    registration.send(.registrationAlertDismissed)
                },
            ]
        }
        if state.isPresentingCancelConfirm {
            return [
                AvailableAction("confirmClose", summary: "終了の確認で「終了する」を押す") { _ in
                    registration.send(.cancelConfirmed)
                },
                AvailableAction("continueRegistration", summary: "終了の確認を閉じて登録を続ける") { _ in
                    registration.send(.cancelConfirmDismissed)
                },
            ]
        }
        if let invitation = state.sharingInvitation {
            return [
                AvailableAction(
                    "finishShare",
                    summary: "共有シートを閉じる（completed: 共有まで完了したなら`true`、キャンセルなら`false`）",
                    arguments: ["completed"]
                ) { arguments in
                    registration.send(.shareSheetClosed)
                    registration.send(.shareSheetFinished(invitation, isCompleted: arguments["completed"] == "true"))
                },
            ]
        }
        return []
    }

    /// 相手がいなければ招待リンクの導線を、いれば「登録を開始する」（OK・キャンセルの確認つき）を出す。確定した後は待つだけ
    func scanningActions(
        _ registration: CohabitantRegistrationViewModel,
        scanning: CohabitantRegistrationState.Scanning
    ) -> [AvailableAction] {
        guard registration.state.registration?.connectedPeers.isEmpty == false else {
            guard registration.isInvitationAvailable else { return [] }
            return [
                AvailableAction("invite", summary: "「リンクで招待」を押す（招待を発行して共有シートを出す）") { _ in
                    registration.send(.inviteTapped)
                },
            ]
        }
        guard !scanning.isConfirmed else { return [] }
        return [
            AvailableAction("startRegistration", summary: "「登録を開始する」を押し、確認で「OK」を押す") { _ in
                registration.send(.membersConfirmed(isOK: true))
            },
            AvailableAction("cancelStartRegistration", summary: "「登録を開始する」を押し、確認で「キャンセル」を押す") { _ in
                registration.send(.membersConfirmed(isOK: false))
            },
        ]
    }

    func closeRegistrationAction(_ registration: CohabitantRegistrationViewModel) -> AvailableAction {
        AvailableAction("close", summary: "閉じるボタンを押す（終了するかを確かめる）") { _ in
            registration.send(.closeTapped)
        }
    }

}

@MainActor
public extension AgentSession.Root {

    /// 近くの相手とP2Pで登録する画面を開く元の画面
    ///
    /// 落ち着いた後、iOSで画面の表示が変わるのに合わせて、相手を探す画面の表示・非表示と閉じたことを代役がViewModelへ伝える
    static func cohabitantRegistration(_ host: any CohabitantRegistrationHosting) -> Self {
        Self(
            screen: { $0.cohabitantRegistrationScreen(host) },
            snapshot: { $0.cohabitantRegistrationSnapshot(host, actions: $1) },
            actions: { $0.cohabitantRegistrationActions(host) },
            didSettle: { _ in host.didSettle() }
        )
    }

}
