//
//  WelcomeViewModel.swift
//  LocalPackage
//

import HometeDomain
import Observation

/// ログイン前にアプリを紹介する説明画面の、匿名で始める操作・招待の案内・Apple IDでのログインのシート
///
/// iOSの`WelcomeScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// 「はじめる」は裏で匿名サインインし、ニックネーム登録へ進む（ADR-0054）。
/// - Note: 匿名サインインに成功すると、認証状態の変化を受けたRootViewが画面ごと取り除く。
///         遷移が終わる前に説明画面へ戻ったように見えないよう、`LoginViewModel`と同じく成功しても通信中の表示を戻さない
@MainActor
@Observable
public final class WelcomeViewModel {

    public struct State: Equatable, Sendable {

        /// 招待リンクを開いてから起動した人に出す、誰から招待が届いているかの案内
        public var invitation: WelcomeInvitation
        /// 全画面の通信中の表示を出しているか
        public var isLoading: Bool
        /// 出しているエラー。閉じたらnilに戻す
        public var error: DomainError?

        public init(invitation: WelcomeInvitation = .none, isLoading: Bool = false, error: DomainError? = nil) {
            self.invitation = invitation
            self.isLoading = isLoading
            self.error = error
        }

    }

    public enum Action: Equatable, Sendable {

        /// 保持している招待トークンが変わった（表示したときも送る）。無ければnil
        case invitationTokenChanged(String?)
        /// 「はじめる」を押した
        case startTapped
        /// 「すでにアカウントをお持ちの方」を押した。Apple IDでのログインをシートで出す
        case existingAccountTapped
        /// ログインのシートを下へスワイプして閉じた
        case loginDismissed
        /// サインインの後にアカウントを取得できなかった
        case accountLoadFailed(DomainError)
        case errorDismissed

    }

    enum Message {

        case action(Action)
        /// - Parameter generation: 読み込みを始めたときの`invitationGeneration`。新しいトークンの読み込みが始まっていたら捨てる
        case invitationLoaded(generation: Int, WelcomeInvitation)
        case startFinished(Result<Void, any Error>)

    }

    public private(set) var state = State()
    /// シートで出しているApple IDでのログイン。出していなければnil
    public private(set) var login: LoginViewModel?
    /// 閉じたか。以降に届いた操作・非同期の結果は捨てる
    public private(set) var isClosed = false

    @ObservationIgnored private let accountAuthStore: AccountAuthStore
    @ObservationIgnored private let cohabitantInvitationClient: CohabitantInvitationClient
    @ObservationIgnored private let tasks: TaskTracker
    /// 招待の読み込みを始めるたびに増やす。前のトークンの結果で案内を上書きしないためのもの
    @ObservationIgnored private var invitationGeneration = 0

    public init(
        accountAuthStore: AccountAuthStore,
        cohabitantInvitationClient: CohabitantInvitationClient,
        tasks: TaskTracker = TaskTracker()
    ) {
        self.accountAuthStore = accountAuthStore
        self.cohabitantInvitationClient = cohabitantInvitationClient
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 画面が消えたときに呼ぶ。以降の操作と、途中だった処理の結果を反映しない
    public func close() {
        isClosed = true
        login?.close()
        login = nil
    }

}

// MARK: - 状態の変更

private extension WelcomeViewModel {

    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case let .invitationLoaded(generation, invitation):
            guard generation == invitationGeneration else { return }
            state.invitation = invitation

        case .startFinished(.success):
            break

        case let .startFinished(.failure(error)):
            state.isLoading = false
            state.error = DomainError.make(error)
        }
    }

    func handle(_ action: Action) {
        switch action {
        case let .invitationTokenChanged(token):
            loadInvitation(token: token)

        case .startTapped:
            guard !state.isLoading else { return }
            state.isLoading = true
            startAnonymously()

        case .existingAccountTapped:
            guard login == nil else { return }
            login = LoginViewModel(accountAuthStore: accountAuthStore, tasks: tasks)

        case .loginDismissed:
            login?.close()
            login = nil

        case let .accountLoadFailed(error):
            // ログインのシートを出しているなら、Apple IDでのログインの失敗なのでシートに出す
            if let login {
                login.send(.accountLoadFailed(error))
                return
            }
            state.isLoading = false
            state.error = error

        case .errorDismissed:
            state.error = nil
        }
    }

    /// 取得に失敗した・無効な招待のときは案内を出さず、通常の説明画面にする（参加の可否はログイン後の参加確認で伝える）
    func loadInvitation(token: String?) {
        invitationGeneration += 1
        // 取得の間も前の招待者名が出続けないよう、先に消しておく
        state.invitation = .none
        guard let token else { return }

        let generation = invitationGeneration
        tasks.run { [cohabitantInvitationClient] in
            let invitation: WelcomeInvitation
            do {
                let summary = try await cohabitantInvitationClient.fetch(token)
                let inviterName = summary.inviterName.flatMap { $0.isEmpty ? nil : $0 }
                invitation = .invited(inviterName: inviterName)
            } catch {
                invitation = .none
            }
            self.update(.invitationLoaded(generation: generation, invitation))
        }
    }

    func startAnonymously() {
        tasks.run {
            do {
                try await self.accountAuthStore.startAnonymously()
                self.update(.startFinished(.success(())))
            } catch {
                self.update(.startFinished(.failure(error)))
            }
        }
    }

}
