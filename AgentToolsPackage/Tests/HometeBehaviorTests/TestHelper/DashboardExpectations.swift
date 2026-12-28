//
//  DashboardExpectations.swift
//  AgentToolsPackage
//

import HometeIntrospection

/// ダッシュボードのシナリオ（`dashboard`・`dashboard-premium`・`dashboard-load-fails-once`）の期待値
enum DashboardExpectations {

    static let laundry = HouseworkSnapshot(id: "laundry", title: "洗濯", point: 10)
    static let trash = HouseworkSnapshot(id: "trash", title: "ゴミ出し", point: 5)
    static let window = HouseworkSnapshot(id: "window", title: "窓拭き", point: 15)

    /// 始めた時点の今日の家事。洗濯が未完了、パートナーの料理が完了済み
    static let todayAtStart = TodayHouseworkSnapshot(incomplete: [laundry], completedCount: 1, totalCount: 2)
    /// 今月の貢献度。パートナーの料理30ptだけ
    static let contributionAtStart = ContributionSummarySnapshot(members: [
        .init(userId: "own", point: 0, achievedCount: 0),
        .init(
            userId: "partner",
            point: 30,
            achievedCount: 1,
            profileImageStoragePath: "Account/partner/ProfileImages/partner.jpg"
        ),
    ])
    /// 始めた時点のやり残し。昨日のゴミ出しだけ（4ヶ月前の窓拭きは、まだ読み込んでいない）
    static let yesterdaySection = PastIncompleteHouseworkSnapshot.Section(date: "2025-12-31", items: [trash])
    /// プレミアムで末尾までスクロールすると読み込む、4ヶ月前のやり残し
    static let fourMonthsAgoSection = PastIncompleteHouseworkSnapshot.Section(date: "2025-09-01", items: [window])
    /// 4ヶ月前の窓拭きの行のメニューに出す操作。家事の翌日は今日ではないので、まわせない
    static let windowMenuActions = ["complete", "remove"]
    /// 励ましのカード。パートナーの料理にまだありがとうを伝えていないので、ありがとうの促しを出す
    static let encouragementAtStart = EncouragementSnapshot(lead: "thanksPrompt", promptCount: 1)
    /// 始めた時点の、行のメニューに出す操作。今日の洗濯は明日へ、昨日のゴミ出しは今日へまわせる
    static let rowMenuActionsAtStart = [
        "laundry": ["complete", "postponeToTomorrow", "remove"],
        "trash": ["complete", "postponeToToday", "remove"],
    ]
    static let menuAction = ActionDescriptor(
        name: "menu",
        summary: "家事の行のメニューで操作を選ぶ（action はその行の menuActions のどれか）",
        arguments: ["id", "action"]
    )

    /// 読み込みを終え、シート・全画面を出していないダッシュボード
    /// - Parameters:
    ///   - isPremium: プレミアムプランのシナリオか。プレミアムでは広告を出さず、テンプレートを登録している
    static func dashboard(
        availableActions: [ActionDescriptor],
        isPremium: Bool = false,
        dashboard: DashboardSnapshot? = nil,
        pastIncompleteHousework: PastIncompleteHouseworkSnapshot = .init(sections: [yesterdaySection]),
        rowMenuActions: [String: [String]] = rowMenuActionsAtStart
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: .dashboard,
            availableActions: availableActions,
            todayHousework: todayAtStart,
            contributionSummary: contributionAtStart,
            dashboard: dashboard ?? .init(
                showsAdvertisement: !isPremium,
                showsTemplateBanner: !isPremium,
                rowMenuActions: rowMenuActions
            ),
            pastIncompleteHousework: pastIncompleteHousework,
            encouragement: encouragementAtStart
        )
    }

    /// ダッシュボードで、シート・全画面を出していないときに実行できる操作
    /// - Parameters:
    ///   - isPremium: プレミアムプランのシナリオか。広告とテンプレートのバナーが出ない
    ///   - hasTodayIncomplete: 今日の未完了の家事があるか
    ///   - hasPastIncomplete: やり残している家事があるか
    static let openThanksAction = ActionDescriptor(
        name: "openThanksPrompt",
        summary: "ありがとうの促しを押す（ありがとうを伝えられる今日の家事の一覧を開く）"
    )

    static func dashboardActions(
        isPremium: Bool,
        hasTodayIncomplete: Bool = true,
        hasPastIncomplete: Bool = true,
        leadsThanksPrompt: Bool = true
    ) -> [ActionDescriptor] {
        // 励ましのカードの先頭がありがとうの促し（始めたときの`encouragementAtStart`）なら、促しのボタンが出る
        var actions = leadsThanksPrompt ? [openThanksAction] : []
        actions += todayActions(hasIncomplete: hasTodayIncomplete)
        if hasTodayIncomplete {
            actions.append(ActionDescriptor(
                name: "openHouseworkDetail",
                summary: "今日の家事の行を押す（家事詳細を開く）",
                arguments: ["id"]
            ))
        }
        if !isPremium {
            actions += [
                ActionDescriptor(name: "removeAds", summary: "広告の下の「広告を消す」を押す（ペイウォールを出す）"),
                ActionDescriptor(
                    name: "openHouseworkTemplate",
                    summary: "家事テンプレートを勧めるバナーを押す（家事テンプレートの画面を出す）"
                ),
            ]
        }
        actions.append(ActionDescriptor(name: "showAnalytics", summary: "「もっと詳しく見る」を押す（分析画面を出す）"))
        if hasPastIncomplete {
            actions += [
                ActionDescriptor(
                    name: "completePast",
                    summary: "やり残している家事の「完了にする」を押す（完了にするシートを出す）",
                    arguments: ["id"]
                ),
                ActionDescriptor(
                    name: "scrollToEnd",
                    summary: "やり残している家事の一覧の末尾までスクロールする（プレミアムなら、さらに前の家事を読み込む）"
                ),
                ActionDescriptor(
                    name: "openPastHouseworkDetail",
                    summary: "やり残している家事の行を押す（家事詳細を開く）",
                    arguments: ["id"]
                ),
            ]
        }
        if hasTodayIncomplete || hasPastIncomplete {
            actions.append(menuAction)
        }
        return actions
    }

}
