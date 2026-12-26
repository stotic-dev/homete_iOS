//
//  DebugMenuViewModel.swift
//  LocalPackage
//

#if DEBUG
import Foundation
import HometeDomain
import Observation

/// 実機で再現しづらいフローを直接呼び出すためのデバッグメニュー
/// - Note: DEBUGビルド限定。本番ビルドには含まれない
@MainActor
@Observable
public final class DebugMenuViewModel {

    /// 全画面で出す画面
    public enum Cover: Equatable, Sendable {

        /// アカウント登録からPaywallまで（ダミーのアカウント・購読情報で動く）
        case onboarding
        /// Paywall
        case paywall
        /// 同居人のP2P登録（グループの作成と同居人IDの保存はモック）
        case cohabitantRegistration

    }

    /// ログイン情報を失効させた結果
    public enum RevokeResult: Equatable, Sendable {

        /// 失効させた（アプリはこのまま）
        case revoked
        /// 失効に失敗した
        case revokeFailed(String)
        /// 失効させた後のトークンの取り直しが成功してしまった（失効が反映されていない）
        case refreshSucceeded
        /// 失効させ、トークンの取り直しに失敗した（ログイン画面に戻る）
        case refreshFailed

    }

    /// 出しているアラート
    public enum Alert: Equatable, Sendable {

        /// 退会してすべてのデータを消すかの確認
        case resetConfirm
        /// データを消せなかった
        case resetFailed(String)
        /// Live Activityを開始できなかった
        case liveActivityFailed(String)
        /// ログイン情報を失効させた結果
        case revokeResult(RevokeResult)

    }

    public struct State: Equatable, Sendable {

        public var cover: Cover?
        public var alert: Alert?
        /// 端末に保存したアプリの評価の記録。まだ記録が無ければ`nil`
        public var appReviewState: AppReviewState?
        /// 退会してデータを消している途中か（全画面の通信中の表示を出す）
        public var isResetting: Bool

        public init(
            cover: Cover? = nil,
            alert: Alert? = nil,
            appReviewState: AppReviewState? = nil,
            isResetting: Bool = false
        ) {
            self.cover = cover
            self.alert = alert
            self.appReviewState = appReviewState
            self.isResetting = isResetting
        }

    }

    public enum Action: Equatable, Sendable {

        /// 画面が出た（アプリの評価の記録を読み直す）
        case appeared
        /// 全画面で出す画面のボタンを押した
        case coverTapped(Cover)
        /// 全画面で出した画面を閉じた
        case coverDismissed
        /// 「グループ登録直後のチュートリアルを表示」を押した
        case registrationTutorialTapped
        /// 「画面ごとのチュートリアルの記録を消す」を押した
        case resetScreenTutorialsTapped
        /// 「ありがとうを促すLive Activityを開始」を押した
        case startLiveActivityTapped
        /// 「表示中のLive Activityを終了」を押した
        case endLiveActivityTapped
        /// アプリの評価を、指定したきっかけで出せる状態にするボタンを押した
        case prepareAppReviewTapped(AppReviewTrigger)
        /// アプリの評価の「記録をリセット」を押した
        case resetAppReviewTapped
        /// 「失効させる（アプリはこのまま）」を押した
        case revokeTapped
        /// 「失効させて、すぐにトークンを取り直す」を押した
        case revokeAndRefreshTapped
        /// 「退会して、はじめから試す」を押した
        case resetAllDataTapped
        /// 退会の確認で「消す」を押した
        case resetConfirmed
        /// アラートを閉じた
        case alertDismissed

    }

    enum Message {

        case action(Action)
        case alertRequested(Alert)
        case resetFinished

    }

    /// デバッグメニューが使う依存
    public struct Dependencies {

        let debugAuthClient: DebugAuthClient
        let appReviewStateClient: AppReviewStateClient
        let screenTutorialStateClient: ScreenTutorialStateClient
        let houseworkEntryHistoryClient: HouseworkEntryHistoryClient
        let debugLocalDataClient: DebugLocalDataClient
        let debugLiveActivityClient: DebugLiveActivityClient
        /// 退会する（`AccountAuthStore.deleteAccount`）
        let deleteAccount: @MainActor () async throws -> Void
        /// グループ登録直後のチュートリアルを始める（`RegistrationTutorialStore.start`）
        let startRegistrationTutorial: @MainActor () async -> Void
        let now: @MainActor () -> Date

        public init(
            appDependencies: AppDependencies,
            deleteAccount: @escaping @MainActor () async throws -> Void,
            startRegistrationTutorial: @escaping @MainActor () async -> Void,
            now: @escaping @MainActor () -> Date
        ) {
            debugAuthClient = appDependencies.debugAuthClient
            appReviewStateClient = appDependencies.appReviewStateClient
            screenTutorialStateClient = appDependencies.screenTutorialStateClient
            houseworkEntryHistoryClient = appDependencies.houseworkEntryHistoryClient
            debugLocalDataClient = appDependencies.debugLocalDataClient
            debugLiveActivityClient = appDependencies.debugLiveActivityClient
            self.deleteAccount = deleteAccount
            self.startRegistrationTutorial = startRegistrationTutorial
            self.now = now
        }

    }

    public private(set) var state = State()

    @ObservationIgnored private let dependencies: Dependencies
    @ObservationIgnored private let tasks: TaskTracker

    public init(dependencies: Dependencies, tasks: TaskTracker = TaskTracker()) {
        self.dependencies = dependencies
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

private extension DebugMenuViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .alertRequested(alert):
            state.alert = alert

        case .resetFinished:
            state.isResetting = false
        }
    }

    func handle(_ action: Action) {
        switch action {
        case .appeared:
            state.appReviewState = dependencies.appReviewStateClient.load()

        case let .coverTapped(cover):
            state.cover = cover

        case .coverDismissed:
            state.cover = nil

        case .resetAllDataTapped:
            state.alert = .resetConfirm

        case .resetConfirmed:
            state.alert = nil
            resetAllData()

        case .alertDismissed:
            state.alert = nil

        case .registrationTutorialTapped, .resetScreenTutorialsTapped, .startLiveActivityTapped,
             .endLiveActivityTapped, .prepareAppReviewTapped, .resetAppReviewTapped,
             .revokeTapped, .revokeAndRefreshTapped:
            perform(action)
        }
    }

    /// 押したボタンの処理を、端末やサーバーに頼む
    func perform(_ action: Action) {
        switch action {
        case .registrationTutorialTapped:
            tasks.run { [dependencies] in await dependencies.startRegistrationTutorial() }

        case .resetScreenTutorialsTapped:
            resetScreenTutorials()

        case .startLiveActivityTapped:
            startLiveActivity()

        case .endLiveActivityTapped:
            tasks.run { [dependencies] in await dependencies.debugLiveActivityClient.endAll() }

        case let .prepareAppReviewTapped(trigger):
            let now = dependencies.now()
            var policy = AppReviewPolicy(savedState: dependencies.appReviewStateClient.load(), now: now)
            policy.makeReadyForDebug(trigger, now: now)
            saveAppReviewState(policy.state)

        case .resetAppReviewTapped:
            saveAppReviewState(AppReviewPolicy(savedState: nil, now: dependencies.now()).state)

        case .revokeTapped:
            revokeRefreshTokens(refreshesIdToken: false)

        case .revokeAndRefreshTapped:
            revokeRefreshTokens(refreshesIdToken: true)

        case .appeared, .coverTapped, .coverDismissed, .resetAllDataTapped, .resetConfirmed, .alertDismissed:
            break
        }
    }

    func saveAppReviewState(_ appReviewState: AppReviewState) {
        dependencies.appReviewStateClient.save(appReviewState)
        state.appReviewState = appReviewState
    }

    func resetScreenTutorials() {
        tasks.run { [dependencies] in
            for screen in ScreenTutorial.allCases {
                await dependencies.screenTutorialStateClient.saveHasSeen(screen, false)
            }
        }
    }

    func startLiveActivity() {
        tasks.run { [dependencies] in
            do {
                try await dependencies.debugLiveActivityClient.start()
            } catch {
                self.update(.alertRequested(.liveActivityFailed("\(error)")))
            }
        }
    }

    /// サーバー側でログイン情報を失効させる
    /// - Note: 失効させただけではクライアントは気付かない。次にトークンを取り直すタイミング
    ///         （多くはアプリの起動時）にFirebase Authが自動サインアウトする。
    ///         `refreshesIdToken`なら直後にトークンを取り直し、その場で自動サインアウトさせる
    func revokeRefreshTokens(refreshesIdToken: Bool) {
        tasks.run { [dependencies] in
            let result: RevokeResult
            do {
                try await dependencies.debugAuthClient.revokeOwnRefreshTokens()
                result = refreshesIdToken ? await Self.refreshIdToken(dependencies.debugAuthClient) : .revoked
            } catch {
                result = .revokeFailed("\(error)")
            }
            self.update(.alertRequested(.revokeResult(result)))
        }
    }

    /// 失効させた直後にトークンを取り直す
    /// - Note: 失効済みなら更新は失敗するはずなので、成功した場合は失効が効いていない
    static func refreshIdToken(_ debugAuthClient: DebugAuthClient) async -> RevokeResult {
        do {
            try await debugAuthClient.refreshIdToken()
            return .refreshSucceeded
        } catch {
            return .refreshFailed
        }
    }

    /// 退会してから、端末に残したデータを消す
    /// - Note: 退会に失敗したら端末のデータは残す。消してしまうと、アカウントが残ったまま端末の記録だけが無くなる。
    ///         退会するとサインアウトして説明画面に戻るが、この画面が閉じた後も最後まで消す
    func resetAllData() {
        guard !state.isResetting else { return }
        state.isResetting = true
        tasks.run { [dependencies] in
            do {
                try await dependencies.deleteAccount()
            } catch {
                self.update(.resetFinished)
                self.update(.alertRequested(.resetFailed("\(error)")))
                return
            }
            do {
                try await dependencies.houseworkEntryHistoryClient.save(.init(items: []))
            } catch {
                print("failed to remove housework entry history: \(error)")
            }
            await dependencies.debugLocalDataClient.removeAll()
            self.update(.resetFinished)
        }
    }

}
#endif
