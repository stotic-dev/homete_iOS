//
//  IncompleteHouseworkListViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// ダッシュボードから開く、今日の未完了の家事の一覧の状態と操作
///
/// iOSの`IncompleteHouseworkListScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// 家事の一覧の正は`HouseworkListStore`で、`summary`はその写しを今日の分に絞ったもの。
/// 完了にするシートと、行のクイックアクション（まわす前の確認を含む）は子のViewModel（`completion`・`quickActions`）として持つ。
/// 行を押したときの家事詳細への遷移は、ナビゲーションを持つ呼び出し元に任せる。
@MainActor
@Observable
public final class IncompleteHouseworkListViewModel {

    /// 一覧を組み立てるのに使う、画面の外から決まる値
    public struct Context: Equatable, Sendable {

        public var now: Date
        /// 操作している本人
        public var account: Account
        public var members: CohabitantMemberList
        /// 日付ごとのテンプレートの家事。今日の未登録のテンプレートの家事も一覧に並ぶ
        public var templateContext: HouseworkTemplateContext

        public init(
            now: Date,
            account: Account,
            members: CohabitantMemberList,
            templateContext: HouseworkTemplateContext
        ) {
            self.now = now
            self.account = account
            self.members = members
            self.templateContext = templateContext
        }

    }

    public enum Action: Equatable, Sendable {

        /// 日付・アカウント・メンバー・テンプレートが変わった
        case contextChanged(Context)
        /// 家事の「完了にする」を押した
        case completeTapped(id: String)
        /// 家事の行のメニューで操作を選んだ
        case menuActionSelected(HouseworkQuickAction, id: String)
        /// 完了にするハーフモーダルを下へスワイプして閉じた
        case completionDismissed

    }

    public private(set) var context: Context {
        didSet {
            guard context != oldValue else { return }
            quickActions.send(.contextChanged(.init(
                account: context.account,
                now: context.now,
                templateContext: context.templateContext
            )))
        }
    }

    /// 出している、完了にするハーフモーダル
    public private(set) var completion: HouseworkCompleteViewModel?
    /// 家事の行のクイックアクション
    public let quickActions: HouseworkQuickActionViewModel

    @ObservationIgnored private let houseworkListStore: HouseworkListStore
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let tasks: TaskTracker

    public init(
        context: Context,
        houseworkListStore: HouseworkListStore,
        calendar: Calendar,
        tasks: TaskTracker
    ) {
        self.context = context
        quickActions = HouseworkQuickActionViewModel(
            context: .init(account: context.account, now: context.now, templateContext: context.templateContext),
            step: .dashboard,
            houseworkListStore: houseworkListStore,
            calendar: calendar,
            tasks: tasks
        )
        self.houseworkListStore = houseworkListStore
        self.calendar = calendar
        self.tasks = tasks
    }

    /// 今日の家事の一覧と進み具合
    public var summary: TodayHouseworkSummary {
        .make(
            storedAllItems: houseworkListStore.items,
            template: context.templateContext.templateOfDay(by: context.now, calendar: calendar),
            now: context.now,
            calendar: calendar
        )
    }

    /// 家事の行のメニューに出す操作
    /// - Note: 未完了の家事だけを並べるため、ありがとうと手伝った人の追加は出ない
    public func menuActions(for item: HouseworkBoardItem) -> [HouseworkQuickAction] {
        quickActions.menuActions(for: item, canAddHelper: false)
    }

    public func send(_ action: Action) {
        switch action {
        case let .contextChanged(context):
            self.context = context

        case let .completeTapped(id):
            guard let item = incompleteItem(id: id) else { return }
            presentCompletion(for: item)

        case let .menuActionSelected(quickAction, id):
            guard let item = incompleteItem(id: id) else { return }
            if quickAction == .complete {
                presentCompletion(for: item)
            } else {
                quickActions.send(.actionSelected(quickAction, item: item))
            }

        case .completionDismissed:
            guard completion != nil else { return }
            closeCompletion()
        }
    }

}

private extension IncompleteHouseworkListViewModel {

    func incompleteItem(id: String) -> HouseworkBoardItem? {
        summary.incompleteItems.first { $0.id == id }
    }

    func presentCompletion(for item: HouseworkBoardItem) {
        // 別の家事のシートを出している間は受け付けない
        guard completion == nil else { return }
        completion = HouseworkCompleteViewModel(
            item: item,
            step: .dashboard,
            members: context.members,
            account: context.account,
            houseworkListStore: houseworkListStore,
            tasks: tasks,
            onFinish: { [weak self] outcome in
                // 閉じた後に完了が失敗したら、行のクイックアクションの失敗と同じアラートで出す。シートはもう閉じている
                if case let .failed(error) = outcome {
                    self?.quickActions.send(.completionFailed(error))
                    return
                }
                self?.closeCompletion()
            }
        )
    }

    func closeCompletion() {
        completion?.close()
        completion = nil
    }

}
