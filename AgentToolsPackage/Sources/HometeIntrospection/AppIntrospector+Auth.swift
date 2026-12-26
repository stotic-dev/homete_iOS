//
//  AppIntrospector+Auth.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// ログイン前の説明画面・Apple IDでのログイン・アカウント連携の操作
///
/// Appleのシート（Sign in with Apple）は出さず、閉じたときの結果を`signInWithApple`の`result`で渡す。
/// `success`なら決まったサインインの情報（`AppIntrospector.signInWithAppleResult`）を渡す
extension AppIntrospector {

    static let authActionNames: Set<String> = [
        "start", "openLogin", "signInWithApple", "openAccountLink", "switchAccount", "cancelSwitch",
    ]

    /// Appleのシートが返すサインインの情報。中身は確かめないので決まった値にする
    nonisolated static let signInWithAppleResult = SignInWithAppleResult(
        tokenId: "fixture-apple-token",
        nonce: "fixture-nonce",
        authorizationCode: "fixture-authorization-code"
    )

    func authSnapshot(_ root: AgentSession.AuthRoot, actions: [ActionDescriptor]) -> AppSnapshot {
        switch root {
        case let .welcome(welcome, auth):
            welcomeSnapshot(welcome, auth: auth, actions: actions)

        case let .accountLink(host):
            accountLinkSnapshot(host, actions: actions)

        case let .onboarding(session):
            onboardingSnapshot(session, actions: actions)
        }
    }

    func authScreen(_ root: AgentSession.AuthRoot) -> ScreenName {
        switch root {
        case let .welcome(welcome, _):
            welcome.login == nil ? .welcome : .login

        case let .accountLink(host):
            host.accountLink == nil ? .accountLinkHost : .accountLink

        case let .onboarding(session):
            onboardingScreen(session)
        }
    }

    func authActions(_ root: AgentSession.AuthRoot) -> [AvailableAction] {
        switch root {
        case let .welcome(welcome, _):
            welcomeActions(welcome)

        case let .accountLink(host):
            accountLinkHostActions(host)

        case let .onboarding(session):
            onboardingActions(session)
        }
    }

}

private extension AppIntrospector {

    func welcomeSnapshot(
        _ welcome: WelcomeViewModel,
        auth: AccountAuthStore,
        actions: [ActionDescriptor]
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: currentScreen,
            availableActions: actions,
            auth: AuthSnapshot(auth),
            welcome: WelcomeSnapshot(welcome),
            login: welcome.login.map(LoginSnapshot.init)
        )
    }

    func accountLinkSnapshot(_ host: any AccountLinkHosting, actions: [ActionDescriptor]) -> AppSnapshot {
        AppSnapshot(
            currentScreen: currentScreen,
            availableActions: actions,
            auth: AuthSnapshot(host.accountAuthStore),
            accountLinkHost: AccountLinkHostSnapshot(lastFinish: host.lastFinish),
            accountLink: host.accountLink.map(AccountLinkSnapshot.init)
        )
    }

    /// 説明画面と、そこからシートで出すログインの操作
    ///
    /// 通信中は全画面の通信中の表示で、何も操作できない。サインインに成功しても通信中の表示のまま
    /// （iOSではRootViewが画面ごと差し替える）なので、`auth`が変わったことで確かめる
    func welcomeActions(_ welcome: WelcomeViewModel) -> [AvailableAction] {
        if let login = welcome.login {
            return loginActions(login) { welcome.send(.loginDismissed) }
        }
        let state = welcome.state
        if state.isLoading {
            return []
        }
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    welcome.send(.errorDismissed)
                },
            ]
        }
        return [
            AvailableAction("start", summary: "「はじめる」を押す（匿名でサインインする）") { _ in
                welcome.send(.startTapped)
            },
            AvailableAction("openLogin", summary: "「すでにアカウントをお持ちの方」を押す（ログインをシートで出す）") { _ in
                welcome.send(.existingAccountTapped)
            },
        ]
    }

    func accountLinkHostActions(_ host: any AccountLinkHosting) -> [AvailableAction] {
        guard let accountLink = host.accountLink else {
            // 匿名のときだけ連携を求める
            guard host.accountAuthStore.currentAuth.result?.isAnonymous == true else { return [] }
            return [
                AvailableAction("openAccountLink", summary: "Appleアカウントとの連携を求める画面を出す") { _ in
                    host.openAccountLink()
                },
            ]
        }
        return accountLinkActions(accountLink)
    }

    /// - Parameter dismiss: シートを下へスワイプして閉じたことを、シートを出している親へ伝える
    func loginActions(_ login: LoginViewModel, dismiss: @escaping @MainActor () -> Void) -> [AvailableAction] {
        let state = login.state
        if state.isLoading {
            return []
        }
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    login.send(.errorDismissed)
                },
            ]
        }
        return [
            signInWithAppleAction { login.send(.signInWithAppleFinished($0)) },
            AvailableAction("dismiss", summary: "シートを下へスワイプして閉じる") { _ in
                dismiss()
            },
        ]
    }

}

/// オンボーディングのApple連携のステップでも使う
extension AppIntrospector {

    /// 閉じるボタンは、閉じられる画面のときだけ出る。全画面で出すので、下へのスワイプでは閉じられない
    func accountLinkActions(_ accountLink: AccountLinkViewModel) -> [AvailableAction] {
        let state = accountLink.state
        if state.isLoading {
            return []
        }
        if state.isPresentingExistingAccountAlert {
            return [
                AvailableAction("switchAccount", summary: "確認の「ログインする」を押す（匿名のアカウントを消して切り替える）") { _ in
                    accountLink.send(.switchToExistingAccountTapped)
                },
                AvailableAction("cancelSwitch", summary: "確認の「キャンセル」を押す") { _ in
                    accountLink.send(.cancelSwitchingTapped)
                },
            ]
        }
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    accountLink.send(.errorDismissed)
                },
            ]
        }
        var actions = [signInWithAppleAction { accountLink.send(.signInWithAppleFinished($0)) }]
        if accountLink.isClosable {
            actions.append(AvailableAction("close", summary: "閉じるボタンを押す（連携せずに閉じる）") { _ in
                accountLink.send(.closeTapped)
            })
        }
        return actions
    }

    func signInWithAppleAction(
        _ send: @escaping @MainActor (Result<SignInWithAppleResult, SignInWithAppleFailure>) -> Void
    ) -> AvailableAction {
        AvailableAction(
            "signInWithApple",
            summary: "「Appleでサインイン」を押し、Appleのシートを閉じる（result: success・canceled・failed）",
            arguments: ["result"]
        ) { arguments throws(IntrospectionError) in
            switch arguments["result", default: ""] {
            case "success":
                send(.success(Self.signInWithAppleResult))

            case "canceled":
                send(.failure(.canceled))

            case "failed":
                send(.failure(.failed(.unknown)))

            case let result:
                throw IntrospectionError(
                    code: .invalidArguments,
                    message: "result \(result) は渡せません（success・canceled・failed）"
                )
            }
        }
    }

}

@MainActor
public extension AgentSession.Root {

    /// ログイン前の説明画面と、アカウント連携の画面
    static func auth(_ root: AgentSession.AuthRoot) -> Self {
        Self(
            screen: { $0.authScreen(root) },
            snapshot: { $0.authSnapshot(root, actions: $1) },
            actions: { $0.authActions(root) },
            canGoBack: { _ in root.canDismissSheet }
        )
    }

}

extension AgentSession.AuthRoot {

    /// シートで出したとき、下へスワイプして閉じられるか（doc/adr/0086）。
    /// Apple連携の画面だけが対象で、連携している途中・確認やエラーのアラートを出している間は閉じられない
    @MainActor
    var canDismissSheet: Bool {
        guard case let .accountLink(host) = self, let state = host.accountLink?.state else { return false }
        return !state.isLoading && !state.isPresentingExistingAccountAlert && state.error == nil
    }

}
