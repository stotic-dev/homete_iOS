//
//  AppIntrospector+Dashboard.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// ダッシュボード（今日の家事・貢献度のサマリー・やり残している家事を子に持つ）の状態と操作
extension AppIntrospector {

    static let dashboardActionNames: Set<String> = [
        "retry", "openHouseworkTemplate", "closeHouseworkTemplate", "completePast", "scrollToEnd",
    ]

    func dashboardSnapshot(
        _ dashboard: DashboardViewModel,
        calendar: Calendar,
        actions: [ActionDescriptor]
    ) -> AppSnapshot {
        let summary = dashboard.contributionSummary
        return AppSnapshot(
            currentScreen: currentScreen,
            availableActions: actions,
            todayHousework: TodayHouseworkSnapshot(dashboard.today.summary),
            houseworkComplete: (dashboard.today.completion ?? dashboard.pastIncomplete.completion)
                .map(HouseworkCompleteSnapshot.init),
            contributionSummary: ContributionSummarySnapshot(summary),
            contributionAnalytics: summary.analytics.map { ContributionAnalyticsSnapshot($0, calendar: calendar) },
            dashboard: DashboardSnapshot(dashboard),
            pastIncompleteHousework: PastIncompleteHouseworkSnapshot(dashboard.pastIncomplete, calendar: calendar),
            encouragement: EncouragementSnapshot(dashboard.encouragement)
        )
    }

    func dashboardScreen(_ dashboard: DashboardViewModel) -> ScreenName {
        if dashboard.today.completion != nil || dashboard.pastIncomplete.completion != nil {
            return .houseworkComplete
        }
        if dashboard.contributionSummary.analytics != nil {
            return .contributionAnalytics
        }
        return .dashboard
    }

    func dashboardActions(_ dashboard: DashboardViewModel) -> [AvailableAction] {
        if let completion = dashboard.today.completion {
            return completionActions(completion) { dashboard.today.send(.completionDismissed) }
        }
        if let completion = dashboard.pastIncomplete.completion {
            return completionActions(completion) { dashboard.pastIncomplete.send(.completionDismissed) }
        }
        if dashboard.contributionSummary.analytics != nil {
            return contributionActions(dashboard.contributionSummary)
        }
        // ペイウォール・家事テンプレートの画面は全画面で出るので、閉じるまでダッシュボードの操作はできない
        if dashboard.state.isShowingPaywall {
            return [
                AvailableAction("closePaywall", summary: "ペイウォールを閉じる") { _ in
                    dashboard.send(.paywallDismissed)
                },
            ]
        }
        if dashboard.state.isShowingHouseworkTemplate {
            return [
                AvailableAction("closeHouseworkTemplate", summary: "家事テンプレートの画面を閉じる") { _ in
                    dashboard.send(.houseworkTemplateDismissed)
                },
            ]
        }
        // 読み込み中は画面全体を読み込み中の表示が覆い、失敗したときは中身の代わりにエラーを出す
        if dashboard.state.isLoading {
            return []
        }
        if dashboard.state.loadFailure != nil {
            return [
                AvailableAction("retry", summary: "読み込みに失敗したときの「再読み込み」を押す") { _ in
                    dashboard.send(.retryTapped)
                },
            ]
        }
        return encouragementActions(dashboard.encouragement)
            + todayActions(dashboard.today)
            + dashboardContentActions(dashboard)
            + contributionActions(dashboard.contributionSummary)
            + pastIncompleteActions(dashboard.pastIncomplete)
    }

}

private extension AppIntrospector {

    /// 広告とテンプレートのバナー。iOSでは今日の家事と貢献度のサマリーの間に並ぶ
    func dashboardContentActions(_ dashboard: DashboardViewModel) -> [AvailableAction] {
        var actions: [AvailableAction] = []
        if dashboard.showsAdvertisement {
            actions.append(AvailableAction("removeAds", summary: "広告の下の「広告を消す」を押す（ペイウォールを出す）") { _ in
                dashboard.send(.removeAdsPromotionTapped)
            })
        }
        if dashboard.showsTemplateBanner {
            actions.append(AvailableAction(
                "openHouseworkTemplate",
                summary: "家事テンプレートを勧めるバナーを押す（家事テンプレートの画面を出す）"
            ) { _ in
                dashboard.send(.templateBannerTapped)
            })
        }
        return actions
    }

    func pastIncompleteActions(_ pastIncomplete: PastIncompleteHouseworkViewModel) -> [AvailableAction] {
        // 一覧が空なら、家事の行も一覧の末尾も出ない
        guard !pastIncomplete.list.sections.isEmpty else { return [] }
        return [
            AvailableAction(
                "completePast",
                summary: "やり残している家事の「完了にする」を押す（完了にするシートを出す）",
                arguments: ["id"]
            ) { arguments in
                pastIncomplete.send(.completeTapped(itemId: arguments["id", default: ""]))
            },
            AvailableAction(
                "scrollToEnd",
                summary: "やり残している家事の一覧の末尾までスクロールする（プレミアムなら、さらに前の家事を読み込む）"
            ) { _ in
                pastIncomplete.send(.endAppeared)
            },
        ]
    }

}

@MainActor
public extension AgentSession.Root {

    /// ダッシュボード。今日の家事・貢献度のサマリーカード・やり残している家事を子に持ち、分析画面はカードから出す
    /// - Parameter calendar: やり残している家事の日付・分析画面の期間を日付で出すのに使う
    static func dashboard(_ dashboard: DashboardViewModel, calendar: Calendar) -> Self {
        Self(
            screen: { $0.dashboardScreen(dashboard) },
            snapshot: { $0.dashboardSnapshot(dashboard, calendar: calendar, actions: $1) },
            actions: { $0.dashboardActions(dashboard) }
        )
    }

}
