//
//  HouseworkRequestViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 家事をお願いする人を選ぶハーフモーダルの状態と操作（ADR-0087）
///
/// 1件の家事（家事詳細）と、まとめて選んだ家事（家事ボード）の両方で使う。お願い中の家事なら、お願いし直す。
/// iOSの`HouseworkRequestSheet`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
@MainActor
@Observable
public final class HouseworkRequestViewModel: Identifiable {

    public struct State: Equatable, Sendable {

        /// 選んでいる、お願いする人のユーザーID
        public var selectedMemberId: String?
        /// お願いしている途中か
        public var isSaving: Bool
        /// 直前のお願いが失敗した理由。閉じる操作（`.errorDismissed`）か次のお願いで消える
        public var error: DomainError?

        public init(selectedMemberId: String? = nil, isSaving: Bool = false, error: DomainError? = nil) {
            self.selectedMemberId = selectedMemberId
            self.isSaving = isSaving
            self.error = error
        }

    }

    public enum Action: Equatable, Sendable {

        /// お願いする人を選んだ
        case memberSelected(userId: String)
        case requestTapped
        case closeTapped
        /// エラーの表示を閉じた
        case errorDismissed

    }

    /// 親へ返す結果
    public enum Outcome: Equatable, Sendable {

        case requested
        case cancelled

    }

    enum Message {

        case action(Action)
        case requestFinished(Result<Void, DomainError>)

    }

    public nonisolated let id: String
    /// お願いする家事
    public let items: [HouseworkBoardItem]
    /// お願いする人として選べるメンバー（自分と、1件の家事なら今お願いしている人を除く）
    public let selectableMembers: [CohabitantMember]
    public private(set) var state: State
    /// 結果を返したか、親が提示をやめたか。以降に届いた操作・非同期の結果は捨てる
    public private(set) var isClosed = false

    @ObservationIgnored private let step: HouseworkRequestAnalyticsStep
    @ObservationIgnored private let account: Account
    @ObservationIgnored private let houseworkListStore: HouseworkListStore
    @ObservationIgnored private let tasks: TaskTracker
    /// 結果を返したら手放す。iOSの呼び出し側はViewで、`dismiss`などを捕まえるため
    @ObservationIgnored private var onFinish: (@MainActor (Outcome) -> Void)?

    /// - Parameter items: お願いする家事。1件なら、今お願いしている人を選べる人から外す
    public init(
        items: [HouseworkBoardItem],
        step: HouseworkRequestAnalyticsStep,
        members: CohabitantMemberList,
        account: Account,
        houseworkListStore: HouseworkListStore,
        tasks: TaskTracker = TaskTracker(),
        onFinish: @escaping @MainActor (Outcome) -> Void
    ) {
        id = items.map(\.id).joined(separator: ",")
        self.items = items
        let selectableMembers = if let item = items.first, items.count == 1 {
            item.requestCandidates(members: members)
        } else {
            members.others
        }
        self.selectableMembers = selectableMembers
        // 2人暮らしのように選べる人が1人だけなら、最初から選んでおく
        state = State(selectedMemberId: selectableMembers.count == 1 ? selectableMembers.first?.id : nil)
        self.step = step
        self.account = account
        self.houseworkListStore = houseworkListStore
        self.tasks = tasks
        self.onFinish = onFinish
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 親が画面を閉じたときに呼ぶ。以降の操作と、お願いしている途中だった処理の結果を反映しない
    public func close() {
        isClosed = true
        onFinish = nil
    }

}

// MARK: - 状態から求める値

public extension HouseworkRequestViewModel {

    /// お願いできるか
    var canRequest: Bool {
        !state.isSaving && state.selectedMemberId != nil
    }

    /// お願いし直すか（お願いする家事が、どれもお願い中）。シートのタイトルとボタンの文言を変える
    var isReassigning: Bool {
        items.allSatisfy { $0.request != nil }
    }

}

// MARK: - 状態の変更

private extension HouseworkRequestViewModel {

    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case .requestFinished(.success):
            state.isSaving = false
            finish(.requested)

        case let .requestFinished(.failure(error)):
            // 選んだ人は残し、そのまま再試行できるようにする
            state.isSaving = false
            state.error = error
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case let .memberSelected(userId):
            guard !state.isSaving, selectableMembers.contains(where: { $0.id == userId }) else { return }
            state.selectedMemberId = userId

        case .requestTapped:
            // ボタンの非活性だけに頼らず、お願いしている途中の再要求と、選んでいないときはここで捨てる
            guard canRequest, let requesteeId = state.selectedMemberId,
                  let cohabitantId = account.cohabitantId else { return }
            state.isSaving = true
            state.error = nil
            request(requesteeId: requesteeId, cohabitantId: cohabitantId)

        case .closeTapped:
            // お願いしている途中は全画面の通信中の表示で閉じるボタンを押せない
            guard !state.isSaving else { return }
            finish(.cancelled)

        case .errorDismissed:
            state.error = nil
        }
    }

    func request(requesteeId: String, cohabitantId: String) {
        tasks.run { [items, step, account, houseworkListStore] in
            let result: Result<Void, DomainError>
            do {
                try await houseworkListStore.request(
                    targets: items.map(\.originalItem),
                    requesteeId: requesteeId,
                    operatorId: account.id,
                    cohabitantId: cohabitantId,
                    step: step
                )
                result = .success(())
            } catch {
                result = .failure(DomainError.make(error) ?? .other)
            }
            self.update(.requestFinished(result))
        }
    }

    /// 結果を返す。続けて届いた非同期の結果で2度返さないよう、先に閉じる
    func finish(_ outcome: Outcome) {
        let onFinish = onFinish
        close()
        onFinish?(outcome)
    }

}
