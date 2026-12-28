//
//  CohabitantJoinViewModel.swift
//  LocalPackage
//

import HometeDomain
import Observation

/// 招待リンクからグループに参加する画面（シート）の状態と操作
///
/// iOSの`CohabitantJoinView`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集める。
@MainActor
@Observable
public final class CohabitantJoinViewModel {

    public enum Action: Equatable, Sendable {

        /// 「参加する」を押した
        case joinTapped
        /// 閉じるボタンを押した（参加を終えたあとの「はじめる」なども含む）
        case closeTapped

    }

    enum Message {

        case action(Action)
        /// 招待の概要を取得できた
        case summaryFetched(CohabitantInvitationSummary)
        /// 招待の概要を取得できなかった
        case summaryFetchFailed(CohabitantJoinFailure)
        /// 参加し終えた
        case joined(CohabitantJoinResult)
        /// 参加できなかった
        case joinFailed(CohabitantJoinFailure)

    }

    public private(set) var state: CohabitantJoinState = .loading
    /// 閉じるボタンで、画面を出している親へ閉じたことを伝えたか
    public private(set) var isClosed = false

    @ObservationIgnored private let token: String
    @ObservationIgnored private let cohabitantInvitationClient: CohabitantInvitationClient
    @ObservationIgnored private let analyticsClient: AnalyticsClient
    @ObservationIgnored private let accountStore: AccountStore
    @ObservationIgnored private let tasks: TaskTracker
    /// 閉じるボタンを押したときに、画面を出している親へ伝える。閉じたら手放す
    @ObservationIgnored private var onClose: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - token: 招待リンクのトークン
    ///   - onClose: 閉じるボタンを押したときに、画面を出している親へ伝える
    public init(
        token: String,
        cohabitantInvitationClient: CohabitantInvitationClient,
        analyticsClient: AnalyticsClient,
        accountStore: AccountStore,
        tasks: TaskTracker,
        onClose: @escaping @MainActor () -> Void
    ) {
        self.token = token
        self.cohabitantInvitationClient = cohabitantInvitationClient
        self.analyticsClient = analyticsClient
        self.accountStore = accountStore
        self.tasks = tasks
        self.onClose = onClose
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 画面が出たときに、参加前に表示する招待の概要を取得する。取得し終えるまで待つ
    ///
    /// 取得中に画面を閉じたら（SwiftUIの`.task`がキャンセルされたら）、失敗として数えない。
    /// そのため`send(_:)`ではなく、画面の`.task`から呼ぶ
    /// - Note: 無効・期限切れは参加ボタンを押す前に失敗表示へ倒す。クリップボード経由など
    ///         誤ったリンクを拾う可能性がある経路でも、参加先を目視で確認できるようにする
    public func appear() async {
        guard state == .loading else { return }

        do {
            let summary = try await cohabitantInvitationClient.fetch(token)
            update(.summaryFetched(summary))
        } catch {
            guard !Task.isCancelled else { return }
            update(.summaryFetchFailed(CohabitantJoinFailure(error)))
        }
    }

}

private extension CohabitantJoinViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .summaryFetched(summary):
            state = .confirming(summary)

        case let .summaryFetchFailed(failure):
            state = .failed(failure)
            analyticsClient.log(.cohabitantInvitation(.joinFailed(failure)))

        case let .joined(result):
            applyJoinResult(result)

        case let .joinFailed(failure):
            state = .failed(failure)
            analyticsClient.log(.cohabitantInvitation(.joinFailed(failure)))
            analyticsClient.log(.cohabitantRegistration(.completed(method: .link, isSuccess: false)))
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case .joinTapped:
            guard case .confirming = state else { return }
            state = .processing
            analyticsClient.log(.cohabitantRegistration(.started(method: .link)))
            let token = token
            let cohabitantInvitationClient = cohabitantInvitationClient
            tasks.run {
                do {
                    let result = try await cohabitantInvitationClient.join(token)
                    self.update(.joined(result))
                } catch {
                    self.update(.joinFailed(CohabitantJoinFailure(error)))
                }
            }

        case .closeTapped:
            guard !isClosed else { return }
            isClosed = true
            let onClose = onClose
            self.onClose = nil
            onClose?()
        }
    }

    func applyJoinResult(_ result: CohabitantJoinResult) {
        // サーバ側でアカウントの更新まで済んでいるため、オンメモリの状態だけ揃える
        accountStore.applyCohabitantId(result.cohabitantId)

        guard result.isNewMember else {
            // 自分のグループのリンクを開いただけなので、登録の完了としては数えない
            state = .alreadyMember
            analyticsClient.log(.cohabitantInvitation(.joinAlreadyMember))
            return
        }

        state = .completed
        analyticsClient.log(.cohabitantInvitation(.joinSucceeded))
        analyticsClient.log(.cohabitantRegistration(.completed(method: .link, isSuccess: true)))
    }

}
