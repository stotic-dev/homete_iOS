//
//  AccountLinkViewModel.swift
//  LocalPackage
//

import HometeDomain
import Observation

/// 匿名のアカウントをAppleアカウントと連携する画面の状態と、連携・既存のアカウントへの切り替え
///
/// iOSの`AccountLinkScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// Appleのシートは画面のボタンが出し、その結果（`SignInWithAppleResult`か失敗）だけをここで受け取る。
/// Appleアカウントがすでに別のアカウントで使われていたら、そのアカウントへ切り替えるかを確認する。
@MainActor
@Observable
public final class AccountLinkViewModel {

    public struct State: Equatable, Sendable {

        /// 全画面の通信中の表示を出しているか
        public var isLoading: Bool
        /// 出しているエラー。閉じたらnilに戻す
        public var error: DomainError?
        /// 「このAppleアカウントは、すでに使われています」の確認を出しているか
        public var isPresentingExistingAccountAlert: Bool

        public init(
            isLoading: Bool = false,
            error: DomainError? = nil,
            isPresentingExistingAccountAlert: Bool = false
        ) {
            self.isLoading = isLoading
            self.error = error
            self.isPresentingExistingAccountAlert = isPresentingExistingAccountAlert
        }

    }

    public enum Action: Equatable, Sendable {

        /// Appleのシートが閉じた。キャンセルも届く
        case signInWithAppleFinished(Result<SignInWithAppleResult, SignInWithAppleFailure>)
        /// 確認で「ログインする」を押した。匿名のアカウントを消して、既存のアカウントへ切り替える
        case switchToExistingAccountTapped
        /// 確認で「キャンセル」を押した
        case cancelSwitchingTapped
        /// 確認が閉じた
        case existingAccountAlertDismissed
        /// 閉じるボタンを押した。閉じられる画面のときだけ出す
        case closeTapped
        case errorDismissed

    }

    enum Message {

        case action(Action)
        case linkFinished(Result<Void, any Error>)
        case switchFinished(Result<Void, any Error>)

    }

    public private(set) var state = State()
    /// 閉じたか。以降に届いた操作・非同期の結果は捨てる
    public private(set) var isClosed = false

    /// 連携を求めた場所
    public let entry: AccountLinkEntry
    /// 閉じるボタンを出すか。出さなければ連携を必須にする
    public let isClosable: Bool

    @ObservationIgnored private let accountAuthStore: AccountAuthStore
    @ObservationIgnored private let analyticsClient: AnalyticsClient
    @ObservationIgnored private let tasks: TaskTracker
    /// すでに別のアカウントで使われていたAppleアカウントの認証情報。切り替えるかキャンセルするまで持つ
    @ObservationIgnored private var existingAccountCredential: ExistingAccountCredential?
    /// 閉じたら手放す。iOSの呼び出し側はViewで、`dismiss`などを捕まえるため
    @ObservationIgnored private var onClose: (@MainActor () -> Void)?
    @ObservationIgnored private var onCompleted: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - entry: 連携を求めた場所
    ///   - onClose: 連携せずに閉じたとき。`nil`なら閉じるボタンを出さない（連携を必須にする）
    ///   - onCompleted: 連携した、または既存のアカウントへ切り替えたとき
    public init(
        entry: AccountLinkEntry,
        accountAuthStore: AccountAuthStore,
        analyticsClient: AnalyticsClient,
        tasks: TaskTracker = TaskTracker(),
        onClose: (@MainActor () -> Void)?,
        onCompleted: @escaping @MainActor () -> Void
    ) {
        self.entry = entry
        isClosable = onClose != nil
        self.accountAuthStore = accountAuthStore
        self.analyticsClient = analyticsClient
        self.tasks = tasks
        self.onClose = onClose
        self.onCompleted = onCompleted
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 閉じるボタンで閉じたときに呼ぶ。以降の操作と、途中だった処理の結果を反映しない
    /// - Note: 画面の`onDisappear`では呼ばない。上に別の画面が重なっただけでも呼ばれるため
    public func close() {
        isClosed = true
        onClose = nil
        onCompleted = nil
    }

}

// MARK: - 状態の変更

private extension AccountLinkViewModel {

    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case .linkFinished(.success):
            state.isLoading = false
            log(.success)
            onCompleted?()

        case let .linkFinished(.failure(AccountLinkError.credentialAlreadyInUse(credential))):
            state.isLoading = false
            existingAccountCredential = credential
            state.isPresentingExistingAccountAlert = true

        case let .linkFinished(.failure(error)), let .switchFinished(.failure(error)):
            state.isLoading = false
            log(.failure)
            state.error = DomainError.make(error)

        case .switchFinished(.success):
            state.isLoading = false
            log(.conflictSwitched)
            onCompleted?()
        }
    }

    func handle(_ action: Action) {
        switch action {
        case let .signInWithAppleFinished(result):
            handleSignInWithApple(result)

        case .switchToExistingAccountTapped:
            state.isPresentingExistingAccountAlert = false
            guard !state.isLoading, let credential = existingAccountCredential else { return }
            existingAccountCredential = nil
            state.isLoading = true
            switchToExistingAccount(credential)

        case .cancelSwitchingTapped:
            state.isPresentingExistingAccountAlert = false
            existingAccountCredential = nil
            log(.cancel)

        case .existingAccountAlertDismissed:
            // 確認のボタンを押すと、ボタンの操作より先に届くことがある。認証情報はボタンの操作で手放す
            state.isPresentingExistingAccountAlert = false

        case .closeTapped:
            guard isClosable else { return }
            log(.cancel)
            let onClose = onClose
            close()
            onClose?()

        case .errorDismissed:
            state.error = nil
        }
    }

    func handleSignInWithApple(_ result: Result<SignInWithAppleResult, SignInWithAppleFailure>) {
        switch result {
        case let .success(signInResult):
            guard !state.isLoading else { return }
            state.isLoading = true
            link(signInResult)

        case let .failure(failure):
            // Appleのシートを閉じただけなら、連携の画面に留まるので何も送らない
            guard failure != .canceled else { return }
            log(.failure)
            state.error = .failAuth
        }
    }

    func link(_ signInResult: SignInWithAppleResult) {
        tasks.run {
            do {
                try await self.accountAuthStore.linkWithApple(signInResult)
                self.update(.linkFinished(.success(())))
            } catch {
                self.update(.linkFinished(.failure(error)))
            }
        }
    }

    func switchToExistingAccount(_ credential: ExistingAccountCredential) {
        tasks.run {
            do {
                try await self.accountAuthStore.switchToExistingAccount(credential)
                self.update(.switchFinished(.success(())))
            } catch {
                self.update(.switchFinished(.failure(error)))
            }
        }
    }

    func log(_ result: AccountLinkAnalyticsResult) {
        analyticsClient.log(.accountLink(.init(entry: entry, result: result)))
    }

}
