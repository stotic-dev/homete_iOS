//
//  HouseworkQuickActionViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 家事の行のクイックアクション（長押し・その他ボタンのメニュー）と、別の日へまわす前の確認の状態と操作
///
/// 家事ボード・未完了の家事の一覧の画面のViewModelが子として持つ（doc/adr/0072）。
/// その場で書き込む操作（「やらない」・「もう一度やる」・「未完了に戻す」・「明日にまわす」・「今日にまわす」）だけを受け持つ。
/// 「完了にする」「ありがとう」「手伝った人を追加」は入力用のシートを出すので、親のViewModelが受け持つ。
@MainActor
@Observable
public final class HouseworkQuickActionViewModel {

    /// メニューを組み立て、書き込むのに使う、画面の外から決まる値
    public struct Context: Equatable, Sendable {

        /// 操作している本人
        public var account: Account
        public var now: Date
        /// まわす先のテンプレートの家事を見るのに使う
        public var templateContext: HouseworkTemplateContext

        public init(account: Account, now: Date, templateContext: HouseworkTemplateContext) {
            self.account = account
            self.now = now
            self.templateContext = templateContext
        }

    }

    public struct State: Equatable, Sendable {

        /// 出している、別の日へまわす前の確認
        public var postponeConfirmation: HouseworkPostponeConfirmation?
        /// 書き込みで起きたエラー
        public var error: DomainError?

        public init(postponeConfirmation: HouseworkPostponeConfirmation? = nil, error: DomainError? = nil) {
            self.postponeConfirmation = postponeConfirmation
            self.error = error
        }

    }

    public enum Action: Equatable, Sendable {

        /// 日付・テンプレート・ログイン中のアカウントが変わった
        case contextChanged(Context)
        /// メニューで、その場で書き込む操作を選んだ。シートを出す操作（完了・ありがとう・手伝った人）は受け付けない
        case actionSelected(HouseworkQuickAction, item: HouseworkBoardItem)
        /// 確認のアラートで「まわす」「まとめる」を押した
        case postponeConfirmed(HouseworkPostponeConfirmation)
        /// 確認のアラートを閉じた（了承・キャンセルのどちらでも届く）
        case postponeConfirmationDismissed
        /// エラーのアラートを閉じた
        case errorDismissed
        /// 完了にするシートを閉じた後に、完了の書き込みが失敗した。行のクイックアクションの失敗と同じアラートで出す
        case completionFailed(DomainError)

    }

    enum Message {

        case action(Action)
        /// 書き込みが終わった。まわしたときは、まわした結果を持つ
        case writeFinished(Result<HouseworkPostponeResult?, any Error>)

    }

    public private(set) var state = State()
    public private(set) var context: Context

    @ObservationIgnored private let step: HouseworkAnalyticsStep
    @ObservationIgnored private let houseworkListStore: HouseworkListStore
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let tasks: TaskTracker

    /// - Parameter step: どの画面からの操作か（Analytics）
    public init(
        context: Context,
        step: HouseworkAnalyticsStep,
        houseworkListStore: HouseworkListStore,
        calendar: Calendar,
        tasks: TaskTracker
    ) {
        self.context = context
        self.step = step
        self.houseworkListStore = houseworkListStore
        self.calendar = calendar
        self.tasks = tasks
    }

    /// 家事の行のメニューに出す操作
    /// - Parameters:
    ///   - canAddHelper: 手伝った人を足せるかどうか（足せる相手がいないときは出さない）
    ///   - canRequest: お願いできるかどうか（お願いできる相手がいないときと、お願いする画面を出せないときは出さない）
    public func menuActions(
        for item: HouseworkBoardItem,
        canAddHelper: Bool,
        canRequest: Bool = false
    ) -> [HouseworkQuickAction] {
        HouseworkQuickAction.menuActions(
            for: item,
            ownUserId: context.account.id,
            canAddHelper: canAddHelper,
            now: context.now,
            calendar: calendar,
            canRequest: canRequest
        )
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

// MARK: - 状態の変更

extension HouseworkQuickActionViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .writeFinished(.success(.needsConfirmation(confirmation))):
            state.postponeConfirmation = confirmation

        case .writeFinished(.success):
            break

        case let .writeFinished(.failure(error)):
            state.error = DomainError.make(error) ?? .other
        }
    }

}

private extension HouseworkQuickActionViewModel {

    func handle(_ action: Action) {
        switch action {
        case let .contextChanged(context):
            self.context = context

        case let .actionSelected(quickAction, item):
            guard let cohabitantId = context.account.cohabitantId else { return }
            perform(quickAction, on: item, cohabitantId: cohabitantId)

        case let .postponeConfirmed(confirmation):
            state.postponeConfirmation = nil
            guard let cohabitantId = context.account.cohabitantId else { return }
            postpone(confirmation, cohabitantId: cohabitantId)

        case .postponeConfirmationDismissed:
            state.postponeConfirmation = nil

        case .errorDismissed:
            state.error = nil

        case let .completionFailed(error):
            state.error = error
        }
    }

    func perform(_ quickAction: HouseworkQuickAction, on item: HouseworkBoardItem, cohabitantId: String) {
        switch quickAction {
        case .remove, .redo, .returnToIncomplete:
            let account = context.account
            run { [houseworkListStore, step] in
                try await houseworkListStore.perform(
                    quickAction,
                    on: item,
                    account: account,
                    cohabitantId: cohabitantId,
                    step: step
                )
                return nil
            }

        case .postponeToTomorrow, .postponeToToday:
            guard let destination = HouseworkQuickAction.nextDay(of: item, calendar: calendar) else { return }
            let templateContext = context.templateContext
            run { [houseworkListStore, step] in
                try await houseworkListStore.postponeIfNeeded(
                    item,
                    to: destination,
                    templateContext: templateContext,
                    cohabitantId: cohabitantId,
                    step: step
                )
            }

        case .complete, .request, .sendThanks, .addHelper:
            // シートを出す操作は親のViewModelが受け持つ
            break
        }
    }

    func postpone(_ confirmation: HouseworkPostponeConfirmation, cohabitantId: String) {
        let templateContext = context.templateContext
        run { [houseworkListStore, step] in
            try await houseworkListStore.postpone(
                confirmation,
                templateContext: templateContext,
                cohabitantId: cohabitantId,
                step: step
            )
        }
    }

    func run(_ operation: @escaping @MainActor () async throws -> HouseworkPostponeResult?) {
        tasks.run {
            let result: Result<HouseworkPostponeResult?, any Error>
            do {
                result = try await .success(operation())
            } catch {
                result = .failure(error)
            }
            self.update(.writeFinished(result))
        }
    }

}
