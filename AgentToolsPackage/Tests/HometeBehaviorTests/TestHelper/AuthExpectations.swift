//
//  AuthExpectations.swift
//  AgentToolsPackage
//

import HometeIntrospection

/// 説明画面・ログイン・アカウント連携の行動テストで期待する操作
enum AuthExpectations {

    static let dismissError = ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる")
    static let signInWithApple = ActionDescriptor(
        name: "signInWithApple",
        summary: "「Appleでサインイン」を押し、Appleのシートを閉じる（result: success・canceled・failed）",
        arguments: ["result"]
    )

    /// 説明画面で、何も出していないときの操作
    static let welcomeActions = [
        ActionDescriptor(name: "start", summary: "「はじめる」を押す（匿名でサインインする）"),
        ActionDescriptor(name: "openLogin", summary: "「すでにアカウントをお持ちの方」を押す（ログインをシートで出す）"),
    ]

    /// ログインのシートで、何も出していないときの操作
    static let loginActions = [
        signInWithApple,
        ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる"),
    ]

    /// アカウント連携の画面で、何も出していないときの操作
    /// - Parameter isClosable: 閉じるボタンがあるか
    static func accountLinkActions(isClosable: Bool) -> [ActionDescriptor] {
        guard isClosable else { return [signInWithApple] }
        return [signInWithApple, ActionDescriptor(name: "close", summary: "閉じるボタンを押す（連携せずに閉じる）")]
    }

    static let existingAccountAlertActions = [
        ActionDescriptor(name: "switchAccount", summary: "確認の「ログインする」を押す（匿名のアカウントを消して切り替える）"),
        ActionDescriptor(name: "cancelSwitch", summary: "確認の「キャンセル」を押す"),
    ]

    static let openAccountLink = ActionDescriptor(
        name: "openAccountLink",
        summary: "Appleアカウントとの連携を求める画面を出す"
    )

    /// 匿名でサインインしている
    static let anonymousAuth = AuthSnapshot(accountId: "anonymous", isAnonymous: true)

}
