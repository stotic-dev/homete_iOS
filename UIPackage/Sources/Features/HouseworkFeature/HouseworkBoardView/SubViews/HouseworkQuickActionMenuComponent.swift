//
//  HouseworkQuickActionMenuComponent.swift
//  homete
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HouseworkFeatureUI
import SwiftUI

/// 家事のセルを長押しした際に表示する、ステータスに応じたクイックアクションのメニュー内容
///
/// `.contextMenu { }` の中身として使う。
/// 「完了にする」「ありがとう」「手伝った人を追加」は入力用のハーフモーダルを出すため、その場では実行せず
/// `onSelectComplete`・`onSelectThanks`・`onSelectAddHelper`で呼び出し元に伝える
/// （`.contextMenu`の中からはシートを出せないため）。
/// 「明日にまわす」「今日にまわす」も、確認のアラートが要るときは`onRequestPostponeConfirmation`で呼び出し元に伝える
/// （呼び出し元は`houseworkPostponeConfirmation`でアラートを出す）。
public struct HouseworkQuickActionMenuComponent: View {

    @Environment(HouseworkListStore.self) var houseworkListStore
    @Environment(\.loginContext) var loginContext
    @Environment(\.now) var now
    @Environment(\.calendar) var calendar
    @Environment(\.houseworkTemplateContext) var templateContext

    let item: HouseworkBoardItem
    let step: HouseworkAnalyticsStep
    /// 手伝った人を足せるかどうか（足せる相手がいないときはメニューに出さない）
    let canAddHelper: Bool
    let onSelectComplete: () -> Void
    let onSelectThanks: () -> Void
    let onSelectAddHelper: () -> Void
    let onRequestPostponeConfirmation: (HouseworkPostponeConfirmation) -> Void
    let onError: (Error) -> Void

    public init(
        item: HouseworkBoardItem,
        step: HouseworkAnalyticsStep,
        canAddHelper: Bool,
        onSelectComplete: @escaping () -> Void,
        onSelectThanks: @escaping () -> Void,
        onSelectAddHelper: @escaping () -> Void,
        onRequestPostponeConfirmation: @escaping (HouseworkPostponeConfirmation) -> Void,
        onError: @escaping (Error) -> Void
    ) {
        self.item = item
        self.step = step
        self.canAddHelper = canAddHelper
        self.onSelectComplete = onSelectComplete
        self.onSelectThanks = onSelectThanks
        self.onSelectAddHelper = onSelectAddHelper
        self.onRequestPostponeConfirmation = onRequestPostponeConfirmation
        self.onError = onError
    }

    public var body: some View {
        HouseworkQuickActionMenuContent(actions: actions) { action in
            Task {
                await perform(action)
            }
        }
    }

}

private extension HouseworkQuickActionMenuComponent {

    var actions: [HouseworkQuickAction] {
        HouseworkQuickAction.menuActions(
            for: item,
            ownUserId: loginContext.account.id,
            canAddHelper: canAddHelper,
            now: now,
            calendar: calendar
        )
    }

    func perform(_ action: HouseworkQuickAction) async {
        switch action {
        case .complete:
            onSelectComplete()
            return

        case .sendThanks:
            onSelectThanks()
            return

        case .addHelper:
            onSelectAddHelper()
            return

        case .postponeToTomorrow, .postponeToToday:
            await postponeToNextDay()
            return

        case .remove, .redo, .returnToIncomplete:
            break

        case .request:
            // ダッシュボードのメニューにはお願いを出さない（`canRequest`を渡さない）
            return
        }
        guard let cohabitantId = loginContext.cohabitantId else { return }

        do {
            try await houseworkListStore.perform(
                action,
                on: item,
                account: loginContext.account,
                cohabitantId: cohabitantId,
                step: step
            )
        } catch {
            onError(error)
        }
    }

    /// 家事の日付の翌日へまわす。確かめることがあれば、まわさずに呼び出し元へ伝える
    func postponeToNextDay() async {
        guard let cohabitantId = loginContext.cohabitantId,
              let destination = HouseworkQuickAction.nextDay(of: item, calendar: calendar) else { return }

        do {
            let result = try await houseworkListStore.postponeIfNeeded(
                item,
                to: destination,
                templateContext: templateContext,
                cohabitantId: cohabitantId,
                step: step
            )
            if case let .needsConfirmation(confirmation) = result {
                onRequestPostponeConfirmation(confirmation)
            }
        } catch {
            onError(error)
        }
    }

}
