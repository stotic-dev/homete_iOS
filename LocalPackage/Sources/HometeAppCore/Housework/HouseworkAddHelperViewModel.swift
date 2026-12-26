//
//  HouseworkAddHelperViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 完了した家事に手伝った人を追加するハーフモーダルの状態と操作
///
/// もともとの担当者はそのままにして、手伝ってくれたメンバーを足す。家事の合計ポイントは変えず、追加後の担当者で配り直す。
/// iOSの`HouseworkAddHelperSheet`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
@MainActor
@Observable
public final class HouseworkAddHelperViewModel: Identifiable {

    public struct State: Equatable, Sendable {

        /// 担当者・ポイントの配分
        public var allocation: HouseworkExecutorAllocation
        /// 配分の調整を開いているか
        public var isExpandedAllocation: Bool
        /// 保存している途中か
        public var isSaving: Bool
        /// 直前の保存が失敗した理由。閉じる操作（`.errorDismissed`）か次の保存で消える
        public var error: DomainError?

        public init(
            allocation: HouseworkExecutorAllocation,
            isExpandedAllocation: Bool = false,
            isSaving: Bool = false,
            error: DomainError? = nil
        ) {
            self.allocation = allocation
            self.isExpandedAllocation = isExpandedAllocation
            self.isSaving = isSaving
            self.error = error
        }

    }

    public enum Action: Equatable, Sendable {

        /// 担当者の選択を切り替えた
        case memberToggled(userId: String)
        /// 配分の調整でポイントの割合を変えた
        case percentageChanged(userId: String, percentage: Int)
        /// 画面の部品が配分をまとめて変えた
        case allocationChanged(HouseworkExecutorAllocation)
        case allocationExpandedChanged(Bool)
        case saveTapped
        case closeTapped
        /// エラーの表示を閉じた
        case errorDismissed

    }

    /// 親へ返す結果
    public enum Outcome: Equatable, Sendable {

        case saved
        case cancelled

    }

    enum Message {

        case action(Action)
        case saveFinished(Result<Void, DomainError>)

    }

    public nonisolated let id: String
    public let item: HouseworkBoardItem
    /// 担当者として選べるメンバー（メンバー一覧の並び順。自分が先頭）
    ///
    /// メンバーの読み込み前に開かれた場合は空になり、配分が確定できないため保存できない。
    /// この画面への導線は、足せるメンバーがいるときだけ出す。
    public let selectableMembers: [CohabitantMember]
    public private(set) var state: State
    /// 結果を返したか、親が提示をやめたか。以降に届いた操作・非同期の結果は捨てる
    public private(set) var isClosed = false

    @ObservationIgnored private let step: HouseworkAnalyticsStep
    @ObservationIgnored private let account: Account
    @ObservationIgnored private let houseworkListStore: HouseworkListStore
    @ObservationIgnored private let tasks: TaskTracker
    /// 結果を返したら手放す。iOSの呼び出し側はViewで、`dismiss`などを捕まえるため
    @ObservationIgnored private var onFinish: (@MainActor (Outcome) -> Void)?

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
        selectableMembers = members.value
        state = State(allocation: .forAddingExecutors(
            memberIds: members.value.map(\.id),
            executors: item.executors,
            earnedPoint: item.earnedPoint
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

    /// 親が画面を閉じたときに呼ぶ。以降の操作と、保存している途中だった処理の結果を反映しない
    public func close() {
        isClosed = true
        onFinish = nil
    }

}

// MARK: - 状態から求める値

public extension HouseworkAddHelperViewModel {

    /// 保存できるか
    ///
    /// 配分が確定できることに加えて、保存済みの担当者から変わっていることを条件にする。
    /// 開いて保存しただけで書き込みとAnalyticsのイベントが発生すると、「後から手伝った人を足した」
    /// 件数を数えられなくなるため。
    var canSave: Bool {
        guard !state.isSaving, let shares = try? state.allocation.makeShares() else { return false }
        // ポイントはサーバーが割合から決めるので、担当者と割合が変わったかで見る
        return shares != item.executors.map { .init(userId: $0.userId, percentage: $0.percentage) }
    }

}

// MARK: - 状態の変更

private extension HouseworkAddHelperViewModel {

    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case .saveFinished(.success):
            state.isSaving = false
            finish(.saved)

        case let .saveFinished(.failure(error)):
            // 入力は残し、そのまま再試行できるようにする
            state.isSaving = false
            state.error = error
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case .memberToggled, .percentageChanged, .allocationChanged:
            editAllocation(action)

        case let .allocationExpandedChanged(isExpanded):
            state.isExpandedAllocation = isExpanded

        case .saveTapped:
            // ボタンの非活性だけに頼らず、保存している途中の再要求と、保存できない配分はここで捨てる
            guard canSave, let cohabitantId = account.cohabitantId else { return }
            state.isSaving = true
            state.error = nil
            save(allocation: state.allocation, cohabitantId: cohabitantId)

        case .closeTapped:
            // 保存している途中は全画面の通信中の表示で閉じるボタンを押せない
            guard !state.isSaving else { return }
            finish(.cancelled)

        case .errorDismissed:
            state.error = nil
        }
    }

    /// 担当者・割合の変更。保存している途中は受け付けない
    func editAllocation(_ action: Action) {
        guard !state.isSaving else { return }
        switch action {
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

    func save(allocation: HouseworkExecutorAllocation, cohabitantId: String) {
        tasks.run { [item, step, houseworkListStore] in
            let result: Result<Void, DomainError>
            do {
                try await houseworkListStore.addHelpers(
                    target: item.originalItem,
                    executors: allocation.makeShares(),
                    cohabitantId: cohabitantId,
                    step: step
                )
                result = .success(())
            } catch {
                result = .failure(DomainError.make(error) ?? .other)
            }
            self.update(.saveFinished(result))
        }
    }

    /// 結果を返す。続けて届いた非同期の結果で2度返さないよう、先に閉じる
    func finish(_ outcome: Outcome) {
        let onFinish = onFinish
        close()
        onFinish?(outcome)
    }

}
