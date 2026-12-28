//
//  RegistrationAccountViewModel.swift
//  LocalPackage
//

import HometeDomain
import Observation

/// オンボーディングの最初の、ニックネームの登録
///
/// iOSの`RegistrationAccountScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
@MainActor
@Observable
public final class RegistrationAccountViewModel {

    public struct State: Equatable, Sendable {

        /// 全画面の通信中の表示を出しているか
        public var isLoading: Bool

        public init(isLoading: Bool = false) {
            self.isLoading = isLoading
        }

    }

    public enum Action: Equatable, Sendable {

        /// 入力したニックネームで登録のボタンを押した
        case registerTapped(UserName)

    }

    enum Message {

        case action(Action)
        case registerFinished(Result<Account, any Error>)

    }

    public private(set) var state = State()

    @ObservationIgnored private let authInfo: AccountAuthResult
    @ObservationIgnored private let authSubscriptionSyncUseCase: AuthSubscriptionSyncUseCase
    @ObservationIgnored private let tasks: TaskTracker
    @ObservationIgnored private var onRegistered: (@MainActor (Account) -> Void)?

    /// - Parameter onRegistered: 登録したとき。登録したアカウントを渡す
    public init(
        authInfo: AccountAuthResult,
        authSubscriptionSyncUseCase: AuthSubscriptionSyncUseCase,
        tasks: TaskTracker = TaskTracker(),
        onRegistered: @escaping @MainActor (Account) -> Void
    ) {
        self.authInfo = authInfo
        self.authSubscriptionSyncUseCase = authSubscriptionSyncUseCase
        self.tasks = tasks
        self.onRegistered = onRegistered
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

// MARK: - 状態の変更

private extension RegistrationAccountViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(.registerTapped(userName)):
            guard !state.isLoading else { return }
            state.isLoading = true
            register(userName)

        case let .registerFinished(.success(account)):
            state.isLoading = false
            // 次のステップへ進んだら、この画面には戻らない
            let onRegistered = onRegistered
            self.onRegistered = nil
            onRegistered?(account)

        case let .registerFinished(.failure(error)):
            state.isLoading = false
            print("occurred error: \(error)")
        }
    }

    func register(_ userName: UserName) {
        tasks.run { [authInfo, authSubscriptionSyncUseCase] in
            let result: Result<Account, any Error>
            do {
                let account = try await authSubscriptionSyncUseCase.syncOnRegistered(auth: authInfo, userName: userName)
                result = .success(account)
            } catch {
                result = .failure(error)
            }
            self.update(.registerFinished(result))
        }
    }

}
