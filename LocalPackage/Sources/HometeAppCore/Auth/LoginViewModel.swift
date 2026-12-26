//
//  LoginViewModel.swift
//  LocalPackage
//

import HometeDomain
import Observation

/// すでにアカウントを持っている人の、Apple IDでのログイン
///
/// iOSの`LoginScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// Appleのシートは画面のボタンが出し、その結果（`SignInWithAppleResult`か失敗）だけをここで受け取る。
/// - Note: ログインに成功すると、認証状態の変化を受けたRootViewが画面ごと取り除く。
///         遷移が終わる前にログイン画面へ戻ったように見えないよう、成功しても通信中の表示を戻さない。
///         アカウントの取得に失敗してログイン画面のまま戻ってきたら、`.accountLoadFailed`で戻す
@MainActor
@Observable
public final class LoginViewModel {

    public struct State: Equatable, Sendable {

        /// 全画面の通信中の表示を出しているか
        public var isLoading: Bool
        /// 出しているエラー。閉じたらnilに戻す
        public var error: DomainError?

        public init(isLoading: Bool = false, error: DomainError? = nil) {
            self.isLoading = isLoading
            self.error = error
        }

    }

    public enum Action: Equatable, Sendable {

        /// Appleのシートが閉じた。キャンセルも届く
        case signInWithAppleFinished(Result<SignInWithAppleResult, SignInWithAppleFailure>)
        /// サインインの後にアカウントを取得できなかった
        case accountLoadFailed(DomainError)
        case errorDismissed

    }

    enum Message {

        case action(Action)
        case loginFinished(Result<Void, any Error>)

    }

    public private(set) var state = State()
    /// 閉じたか。以降に届いた操作・非同期の結果は捨てる
    public private(set) var isClosed = false

    @ObservationIgnored private let accountAuthStore: AccountAuthStore
    @ObservationIgnored private let tasks: TaskTracker

    public init(accountAuthStore: AccountAuthStore, tasks: TaskTracker = TaskTracker()) {
        self.accountAuthStore = accountAuthStore
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// シートを閉じたときに、出している説明画面（`WelcomeViewModel`）が呼ぶ。以降の操作と、途中だった処理の結果を反映しない
    public func close() {
        isClosed = true
    }

}

// MARK: - 状態の変更

private extension LoginViewModel {

    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case .loginFinished(.success):
            break

        case let .loginFinished(.failure(error)):
            state.isLoading = false
            state.error = DomainError.make(error)
        }
    }

    func handle(_ action: Action) {
        switch action {
        case let .signInWithAppleFinished(.success(signInResult)):
            guard !state.isLoading else { return }
            state.isLoading = true
            login(signInResult)

        case let .signInWithAppleFinished(.failure(failure)):
            accountAuthStore.recordSignInWithAppleFailure(failure)
            // 自分でシートを閉じたときはエラーを出さない
            guard failure != .canceled else { return }
            state.error = .failAuth

        case let .accountLoadFailed(error):
            state.isLoading = false
            state.error = error

        case .errorDismissed:
            state.error = nil
        }
    }

    func login(_ signInResult: SignInWithAppleResult) {
        tasks.run {
            do {
                try await self.accountAuthStore.login(signInResult)
                self.update(.loginFinished(.success(())))
            } catch {
                self.update(.loginFinished(.failure(error)))
            }
        }
    }

}
