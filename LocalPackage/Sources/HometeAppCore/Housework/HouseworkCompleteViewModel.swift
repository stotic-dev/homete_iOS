//
//  HouseworkCompleteViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 家事を完了にするハーフモーダルの状態と操作
///
/// iOSの`HouseworkCompleteSheet`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
@MainActor
@Observable
public final class HouseworkCompleteViewModel: Identifiable {

    public struct State: Equatable, Sendable {

        /// 頑張り度と、担当者・ポイントの配分
        public var allocation: HouseworkExecutorAllocation
        /// 配分の調整を開いているか
        public var isExpandedAllocation: Bool
        /// 完了の関数の応答を待っているか
        public var isCompleting = false
        /// 担当者へ配るポイントの合計。完了を押すと、応答を待たずに入れてほめる演出に切り替える
        ///
        /// サーバーと同じ規則で手元で出した値。失敗したら消して、入力に戻す
        public var completedPoint: Int?
        /// 応答を待っている間に、ほめる演出を見せ終わったか。応答が来たら閉じる
        public var hasFinishedPraise = false
        /// 直前の完了が失敗した理由。閉じる操作（`.errorDismissed`）か次の完了で消える
        public var error: DomainError?

        public init(
            allocation: HouseworkExecutorAllocation,
            isExpandedAllocation: Bool = false,
            isCompleting: Bool = false,
            completedPoint: Int? = nil,
            hasFinishedPraise: Bool = false,
            error: DomainError? = nil
        ) {
            self.allocation = allocation
            self.isExpandedAllocation = isExpandedAllocation
            self.isCompleting = isCompleting
            self.completedPoint = completedPoint
            self.hasFinishedPraise = hasFinishedPraise
            self.error = error
        }

        /// 頑張り度・担当者を変えられるか。完了にしている途中と完了にした後は変えられない
        public var isEditable: Bool {
            !isCompleting && completedPoint == nil
        }

        /// 完了にできるか
        public var canComplete: Bool {
            isEditable && allocation.validationError == nil
        }

        /// 閉じるボタンを出すか。完了にした後は、演出を見せ終わると自動で閉じるので出さない
        public var canClose: Bool {
            isEditable
        }

        /// シートを下へスワイプして閉じられるか。応答を待っている間は閉じられない（失敗したら入力に戻すため）
        public var canDismiss: Bool {
            !isCompleting
        }

        /// ほめる演出を出しているか
        public var isPraising: Bool {
            completedPoint != nil
        }

    }

    public enum Action: Equatable, Sendable {

        case effortSelected(HouseworkEffort)
        /// 担当者の選択を切り替えた
        case memberToggled(userId: String)
        /// 配分の調整でポイントの割合を変えた
        case percentageChanged(userId: String, percentage: Int)
        /// 画面の部品が配分をまとめて変えた
        case allocationChanged(HouseworkExecutorAllocation)
        case allocationExpandedChanged(Bool)
        case completeTapped
        case closeTapped
        /// ほめる演出を見せ終わった
        case praiseFinished
        /// エラーの表示を閉じた
        case errorDismissed

    }

    /// 親へ返す結果
    public enum Outcome: Equatable, Sendable {

        case completed
        case cancelled

    }

    enum Message {

        case action(Action)
        case completeFinished(Result<Void, DomainError>)

    }

    public nonisolated let id: String
    public let item: HouseworkBoardItem
    /// 担当者として選べるメンバー（メンバー一覧の並び順。自分が先頭）
    public let selectableMembers: [CohabitantMember]
    public private(set) var state: State
    /// 親が提示をやめたか。やめたあとに届いた操作・非同期の結果は捨てる
    public private(set) var isClosed = false

    @ObservationIgnored private let step: HouseworkAnalyticsStep
    @ObservationIgnored private let account: Account
    @ObservationIgnored private let houseworkListStore: HouseworkListStore
    @ObservationIgnored private let tasks: TaskTracker
    @ObservationIgnored private let onFinish: @MainActor (Outcome) -> Void

    public init(
        item: HouseworkBoardItem,
        step: HouseworkAnalyticsStep,
        members: CohabitantMemberList,
        account: Account,
        houseworkListStore: HouseworkListStore,
        tasks: TaskTracker = TaskTracker(),
        onFinish: @escaping @MainActor (Outcome) -> Void
    ) {
        id = item.id
        self.item = item
        // メンバーの読み込み前に開かれても自分だけは選べるようにする
        let selectableMembers = members.value.isEmpty
            ? [.init(
                id: account.id,
                userName: account.userName,
                profileImageStoragePath: account.profileImageStoragePath
            )]
            : members.value
        self.selectableMembers = selectableMembers
        // お願いされた家事は、お願いされた人を担当者の初期値にする。お願いされた人がメンバーにいなければ自分（ADR-0087）
        let requesteeId = item.request?.requesteeId
        let defaultExecutorId = selectableMembers.first { $0.id == requesteeId }?.id ?? account.id
        state = State(allocation: .init(
            memberIds: selectableMembers.map(\.id),
            selectedIds: [defaultExecutorId],
            basePoint: item.originalItem.point
        ))
        self.step = step
        self.account = account
        self.houseworkListStore = houseworkListStore
        self.tasks = tasks
        self.onFinish = onFinish
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 親が画面を閉じたときに呼ぶ。以降の操作と、完了にしている途中だった処理の結果を反映しない
    public func close() {
        isClosed = true
    }

}

private extension HouseworkCompleteViewModel {

    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case .completeFinished(.success):
            state.isCompleting = false
            if state.hasFinishedPraise {
                onFinish(.completed)
            }

        case let .completeFinished(.failure(error)):
            // ほめる演出をやめて入力に戻し、そのまま再試行できるようにする。一覧の家事はStoreが元に戻している
            state.isCompleting = false
            state.completedPoint = nil
            state.hasFinishedPraise = false
            state.error = error
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case .effortSelected, .memberToggled, .percentageChanged, .allocationChanged:
            editAllocation(action)

        case let .allocationExpandedChanged(isExpanded):
            state.isExpandedAllocation = isExpanded

        case .completeTapped:
            // ボタンの非活性だけに頼らず、完了にしている途中の再要求と、確定できない配分はここで捨てる
            guard state.canComplete else { return }
            state.isCompleting = true
            state.error = nil
            // 応答を待たずにほめる。ポイントはサーバーと同じ規則で配る合計（頑張り度で上乗せした後）
            state.completedPoint = state.allocation.totalPoint
            complete(allocation: state.allocation)

        case .closeTapped:
            // 完了にしている途中に閉じると「閉じたのに完了になった」ように見えるので、終わるまで受け付けない
            guard state.canDismiss else { return }
            onFinish(state.isPraising ? .completed : .cancelled)

        case .praiseFinished:
            guard state.isPraising else { return }
            // 応答を待っている間は、失敗したら入力に戻せるよう閉じずに待つ
            guard !state.isCompleting else {
                state.hasFinishedPraise = true
                return
            }
            onFinish(.completed)

        case .errorDismissed:
            state.error = nil
        }
    }

    /// 頑張り度・担当者・割合の変更。完了にしている途中・完了にした後は受け付けない
    func editAllocation(_ action: Action) {
        guard state.isEditable else { return }
        switch action {
        case let .effortSelected(effort):
            state.allocation.updateEffort(effort)

        case let .memberToggled(userId):
            guard state.allocation.canToggle(userId) else { return }
            state.allocation.toggle(userId)

        case let .percentageChanged(userId, percentage):
            state.allocation.updatePercentage(percentage, for: userId)

        case let .allocationChanged(allocation):
            state.allocation = allocation

        default:
            break
        }
    }

    func complete(allocation: HouseworkExecutorAllocation) {
        guard let cohabitantId = account.cohabitantId else {
            update(.completeFinished(.failure(.other)))
            return
        }
        tasks.run { [item, step, account, houseworkListStore] in
            let result: Result<Void, DomainError>
            do {
                try await houseworkListStore.complete(
                    target: item.originalItem,
                    reporter: account,
                    executors: allocation.makeShares(),
                    effort: allocation.effort,
                    comment: "",
                    cohabitantId: cohabitantId,
                    isRegistered: item.isRegistered,
                    step: step
                )
                result = .success(())
            } catch {
                result = .failure(DomainError.make(error) ?? .other)
            }
            self.update(.completeFinished(result))
        }
    }

}
