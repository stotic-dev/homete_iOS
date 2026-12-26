//
//  AuthSnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// 今の認証の状態（`AccountAuthStore.currentAuth`）
///
/// iOSでは、サインインして変わるとRootViewが起動状態を切り替えて画面ごと差し替える。CLIはそこまでは動かさず、ここで見せる
public struct AuthSnapshot: Codable, Equatable, Sendable {

    /// サインインしているアカウントのID。サインインしていなければnil
    public var accountId: String?
    public var isAnonymous: Bool

    public init(accountId: String? = nil, isAnonymous: Bool = false) {
        self.accountId = accountId
        self.isAnonymous = isAnonymous
    }

    @MainActor
    init(_ store: AccountAuthStore) {
        let result = store.currentAuth.result
        self.init(accountId: result?.id, isAnonymous: result?.isAnonymous ?? false)
    }

}

/// ログイン前の説明画面
public struct WelcomeSnapshot: Codable, Equatable, Sendable {

    /// 招待リンクから起動したか
    public var isInvited: Bool
    /// 招待した人の名前。招待されていない・名前が無ければnil
    public var inviterName: String?
    public var isLoading: Bool
    /// `DomainError`の名前
    public var error: String?

    public init(isInvited: Bool = false, inviterName: String? = nil, isLoading: Bool = false, error: String? = nil) {
        self.isInvited = isInvited
        self.inviterName = inviterName
        self.isLoading = isLoading
        self.error = error
    }

    @MainActor
    init(_ viewModel: WelcomeViewModel) {
        let state = viewModel.state
        self.init(isLoading: state.isLoading, error: state.error.map(SnapshotName.error))
        if case let .invited(inviterName) = state.invitation {
            isInvited = true
            self.inviterName = inviterName
        }
    }

}

/// 説明画面からシートで出す、Apple IDでのログイン
public struct LoginSnapshot: Codable, Equatable, Sendable {

    public var isLoading: Bool
    /// `DomainError`の名前
    public var error: String?

    public init(isLoading: Bool = false, error: String? = nil) {
        self.isLoading = isLoading
        self.error = error
    }

    @MainActor
    init(_ viewModel: LoginViewModel) {
        self.init(isLoading: viewModel.state.isLoading, error: viewModel.state.error.map(SnapshotName.error))
    }

}

/// アカウント連携の画面を開く元の画面（代役）
public struct AccountLinkHostSnapshot: Codable, Equatable, Sendable {

    /// 最後にアカウント連携の画面を閉じた理由。まだ閉じていなければnil
    public var lastFinish: AccountLinkFinish?

    public init(lastFinish: AccountLinkFinish? = nil) {
        self.lastFinish = lastFinish
    }

}

/// 匿名のアカウントをAppleアカウントと連携する画面
public struct AccountLinkSnapshot: Codable, Equatable, Sendable {

    /// 連携を求めた場所（`AccountLinkEntry`の名前）
    public var entry: String
    /// 閉じるボタンがあるか
    public var isClosable: Bool
    public var isLoading: Bool
    /// 「このAppleアカウントは、すでに使われています」の確認を出しているか
    public var isPresentingExistingAccountAlert: Bool
    /// `DomainError`の名前
    public var error: String?

    public init(
        entry: String,
        isClosable: Bool,
        isLoading: Bool = false,
        isPresentingExistingAccountAlert: Bool = false,
        error: String? = nil
    ) {
        self.entry = entry
        self.isClosable = isClosable
        self.isLoading = isLoading
        self.isPresentingExistingAccountAlert = isPresentingExistingAccountAlert
        self.error = error
    }

    @MainActor
    init(_ viewModel: AccountLinkViewModel) {
        let state = viewModel.state
        self.init(
            entry: viewModel.entry.rawValue,
            isClosable: viewModel.isClosable,
            isLoading: state.isLoading,
            isPresentingExistingAccountAlert: state.isPresentingExistingAccountAlert,
            error: state.error.map(SnapshotName.error)
        )
    }

}
