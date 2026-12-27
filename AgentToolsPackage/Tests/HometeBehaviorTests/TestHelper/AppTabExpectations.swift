//
//  AppTabExpectations.swift
//  AgentToolsPackage
//

import HometeIntrospection

/// ログイン後のタブの画面（起動のシナリオでホームに入ったとき）の期待値
enum AppTabExpectations {

    static let selectAppTab = ActionDescriptor(
        name: "selectAppTab",
        summary: "タブバーで選んでいないタブを押す（`dashboard`・`homework`）",
        arguments: ["tab"]
    )
    static let openJoin = ActionDescriptor(name: "openJoin", summary: "招待リンクを開く（グループに参加する画面を全画面で出す）")

    /// 家事の無いシナリオで、グループに入ったアカウントでホームに入ったときのダッシュボード（読み込みを終えた状態）
    static func homeDashboard(appLaunch: AppLaunchSnapshot) -> AppSnapshot {
        var snapshot = AppSnapshot(
            currentScreen: .dashboard,
            availableActions: [
                ActionDescriptor(name: "removeAds", summary: "広告の下の「広告を消す」を押す（ペイウォールを出す）"),
                ActionDescriptor(
                    name: "openHouseworkTemplate",
                    summary: "家事テンプレートを勧めるバナーを押す（家事テンプレートの画面を出す）"
                ),
                selectAppTab,
                openJoin,
            ],
            todayHousework: .init(incomplete: [], completedCount: 0, totalCount: 0),
            contributionSummary: .init(members: [
                .init(userId: "own", point: 0, achievedCount: 0),
                .init(
                    userId: "partner",
                    point: 0,
                    achievedCount: 0,
                    profileImageStoragePath: "Account/partner/ProfileImages/partner.jpg"
                ),
            ]),
            dashboard: .init(showsAdvertisement: true, showsTemplateBanner: true),
            pastIncompleteHousework: .init(sections: []),
            encouragement: .init(
                lead: "encouragement",
                comment: "今日はゆっくり過ごせていますか。できることから、少しずつで大丈夫です",
                isGeneratedComment: false
            ),
            appLaunch: appLaunch
        )
        snapshot.appTab = .init(selectedTab: "dashboard")
        return snapshot
    }

    /// グループに入っていないアカウントでホームに入ったとき。未登録のホームの中身は動かさない
    static func unregisteredHome(appLaunch: AppLaunchSnapshot) -> AppSnapshot {
        var snapshot = AppSnapshot(
            currentScreen: .launchHome,
            availableActions: [selectAppTab, openJoin],
            appLaunch: appLaunch
        )
        snapshot.appTab = .init(selectedTab: "dashboard")
        return snapshot
    }

}
