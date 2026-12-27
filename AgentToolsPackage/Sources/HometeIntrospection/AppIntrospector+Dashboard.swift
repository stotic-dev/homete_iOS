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
        "openThanksPrompt", "openPastThanksPrompt", "showMoreIncomplete", "openHouseworkDetail",
        "openPastHouseworkDetail", "menu", "confirmPostpone", "cancelPostpone", "dismissError",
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
            dashboard: DashboardSnapshot(dashboard, calendar: calendar),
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

    /// - Parameter navigation: ダッシュボードからpushで開く画面の並び。iOSでは各コンポーネントが積む
    func dashboardActions(
        _ dashboard: DashboardViewModel,
        navigation: ScreenNavigationPath<DashboardRoute>
    ) -> [AvailableAction] {
        if let completion = dashboard.today.completion {
            return completionActions(completion) { dashboard.today.send(.completionDismissed) }
        }
        if let completion = dashboard.pastIncomplete.completion {
            return completionActions(completion) { dashboard.pastIncomplete.send(.completionDismissed) }
        }
        // 行のクイックアクションの、まわす前の確認・エラーのアラート
        if let actions = quickActionModalActions(dashboard.quickActions) {
            return actions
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
        let push: @MainActor (DashboardRoute) -> Void = { navigation.push($0) }
        return encouragementActions(dashboard.encouragement)
            + thanksPromptActions(dashboard.encouragement, push: push)
            + todaySectionActions(dashboard.today, push: push)
            + dashboardContentActions(dashboard)
            + contributionActions(dashboard.contributionSummary)
            + pastIncompleteActions(dashboard.pastIncomplete)
            + Self.openHouseworkDetailActions(
                "openPastHouseworkDetail",
                summary: "やり残している家事の行を押す（家事詳細を開く）",
                items: dashboard.pastIncomplete.list.sections.flatMap(\.items)
            ) { push(.houseworkDetail($0)) }
            + dashboardMenuActions(dashboard)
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

    /// 励ましのカードのありがとうの促し。先頭のメッセージがありがとうの促しのときだけ、ボタンが出る
    func thanksPromptActions(
        _ encouragement: EncouragementCommentViewModel,
        push: @escaping @MainActor (DashboardRoute) -> Void
    ) -> [AvailableAction] {
        switch encouragement.leadMessage {
        case .thanksPrompt:
            [
                AvailableAction("openThanksPrompt", summary: "ありがとうの促しを押す（ありがとうを伝えられる今日の家事の一覧を開く）") { _ in
                    encouragement.send(.thanksTapped)
                    push(.thanksTargetList)
                },
            ]

        case .pastThanksPrompt:
            [
                AvailableAction("openPastThanksPrompt", summary: "過去のありがとうの促しを押す（過去のありがとう漏れの一覧を開く）") { _ in
                    encouragement.send(.pastThanksTapped)
                    push(.pastThanksTargetList)
                },
            ]

        case .receivedRequest, .encouragement:
            []
        }
    }

    /// 今日の家事の「完了にする」・行・「もっと表示する」
    func todaySectionActions(
        _ today: TodayHouseworkViewModel,
        push: @escaping @MainActor (DashboardRoute) -> Void
    ) -> [AvailableAction] {
        todayActions(today)
            + Self.openHouseworkDetailActions(
                "openHouseworkDetail",
                summary: "今日の家事の行を押す（家事詳細を開く）",
                items: today.summary.displayIncompleteItems
            ) { push(.houseworkDetail($0)) }
            + showMoreIncompleteActions(today, push: push)
    }

    /// 今日の家事の「もっと表示する」。並べきれない未完了の家事があるときだけ出る
    func showMoreIncompleteActions(
        _ today: TodayHouseworkViewModel,
        push: @escaping @MainActor (DashboardRoute) -> Void
    ) -> [AvailableAction] {
        guard today.summary.hasMoreIncomplete else { return [] }
        return [
            AvailableAction("showMoreIncomplete", summary: "今日の家事の「もっと表示する」を押す（今日の未完了の家事の一覧を開く）") { _ in
                push(.incompleteHouseworkList)
            },
        ]
    }

    /// 今日の家事・やり残している家事の行のメニュー（長押し・その他ボタン）。並んでいる家事があるときだけ出る
    func dashboardMenuActions(_ dashboard: DashboardViewModel) -> [AvailableAction] {
        let items = dashboard.menuRowItems
        guard !items.isEmpty else { return [] }
        return [
            menuAction(items: items, menuActions: dashboard.menuActions(for:)) { action, id in
                dashboard.send(.menuActionSelected(action, itemId: id))
            },
        ]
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
    /// - Parameters:
    ///   - calendar: やり残している家事の日付・分析画面の期間を日付で出すのに使う
    ///   - navigation: ダッシュボードからpushで開く画面の並び（iOSでは`HomeView`が持つ）
    ///   - destination: pushした値から開く画面を作る（iOSの`navigationDestination`）
    static func dashboard(
        _ dashboard: DashboardViewModel,
        calendar: Calendar,
        navigation: ScreenNavigationPath<DashboardRoute>,
        destination: @escaping PushDestination<DashboardRoute>
    ) -> Self {
        .pushing(
            onto: Self(
                screen: { $0.dashboardScreen(dashboard) },
                snapshot: { $0.dashboardSnapshot(dashboard, calendar: calendar, actions: $1) },
                actions: { $0.dashboardActions(dashboard, navigation: navigation) },
                coversTabBar: { _ in dashboard.coversTabBar },
                // 励ましのカードの`onAppear`・`onDisappear`。pushした画面の下は重ねた層が隠し、
                // 分析画面・全画面はダッシュボードの中で出しているので、ここで隠す（完了にするシートの下は見えたまま）
                visibleLifecycles: { _ in
                    guard dashboard.isEncouragementOnScreen else { return [] }
                    let encouragement = dashboard.encouragement
                    return [
                        ScreenLifecycle(
                            encouragement,
                            appeared: { encouragement.send(.appeared) },
                            disappeared: { encouragement.send(.disappeared) }
                        ),
                    ]
                }
            ),
            navigation: navigation,
            destination: destination
        )
    }

}

extension DashboardViewModel {

    /// 励ましのカードが画面に出ているか。分析画面（pushで開く）・ペイウォール・家事テンプレートの画面（全画面）の下では隠れる。
    /// 完了にするシートはシートなので、下のカードは出たまま
    @MainActor
    var isEncouragementOnScreen: Bool {
        contributionSummary.analytics == nil && !state.isShowingPaywall && !state.isShowingHouseworkTemplate
    }

    /// 行のメニューを出せる家事。今日の家事に並ぶ未完了の家事と、やり残している家事
    @MainActor
    var menuRowItems: [HouseworkBoardItem] {
        today.summary.displayIncompleteItems + pastIncomplete.list.sections.flatMap(\.items)
    }

    /// 完了にするシート・まわす前の確認・エラーのアラート・ペイウォール・家事テンプレートの画面（全画面）を出しているか。
    /// 分析画面はpushなのでタブバーは出たまま
    @MainActor
    var coversTabBar: Bool {
        if today.completion != nil || pastIncomplete.completion != nil
            || state.isShowingPaywall || state.isShowingHouseworkTemplate
            || quickActions.state.postponeConfirmation != nil || quickActions.state.error != nil {
            return true
        }
        return contributionSummary.analytics?.state.isPresentedPaywall ?? false
    }

}
