//
//  AppIntrospector+Contribution.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// 貢献度のサマリーカードと分析画面の操作
extension AppIntrospector {

    func contributionActions(_ summary: ContributionSummaryViewModel) -> [AvailableAction] {
        guard let analytics = summary.analytics else {
            // 「もっと詳しく見る」は、今月の記録があるときだけ出る
            guard summary.state.summary.hasData else { return [] }
            return [
                AvailableAction("showAnalytics", summary: "「もっと詳しく見る」を押す（分析画面を出す）") { _ in
                    summary.send(.analyticsTapped)
                },
            ]
        }
        return contributionAnalyticsActions(analytics, summary: summary)
    }

    func contributionAnalyticsActions(
        _ analytics: ContributionAnalyticsViewModel,
        summary: ContributionSummaryViewModel
    ) -> [AvailableAction] {
        // ペイウォールは全画面で出るので、閉じるまで分析画面の操作はできない
        if analytics.state.isPresentedPaywall {
            return [
                AvailableAction("closePaywall", summary: "ペイウォールを閉じる") { _ in
                    analytics.send(.paywallDismissed)
                },
            ]
        }
        var actions: [AvailableAction] = [
            AvailableAction(
                "selectPeriodType",
                summary: "表示する期間の種別を選ぶ（week・month・year）",
                arguments: ["type"]
            ) { arguments throws(IntrospectionError) in
                guard let type = SnapshotName.periodType(named: arguments["type", default: ""]) else {
                    throw IntrospectionError(code: .invalidArguments, message: "type は week・month・year のどれかです")
                }
                analytics.send(.periodTypeSelected(type))
            },
            AvailableAction("showPreviousPeriod", summary: "前の期間へ戻るボタンを押す") { _ in
                analytics.send(.previousPeriodTapped)
            },
        ]
        if !analytics.isLatestPeriod {
            actions.append(AvailableAction("showNextPeriod", summary: "次の期間へ進むボタンを押す") { _ in
                analytics.send(.nextPeriodTapped)
            })
        }
        if analytics.showsLatestAchievedPeriodButton {
            actions.append(AvailableAction(
                "showLatestAchievedPeriod",
                summary: "「直近のデータがある期間を表示」を押す"
            ) { _ in
                analytics.send(.latestAchievedPeriodTapped)
            })
        }
        if analytics.isOverStoragePeriod {
            actions.append(AvailableAction("showPremium", summary: "保存期間の案内でプレミアムプランへのボタンを押す") { _ in
                analytics.send(.upgradeTapped)
            })
        }
        if analytics.isShowAd {
            actions.append(AvailableAction("removeAds", summary: "広告の「広告を非表示にする」を押す") { _ in
                analytics.send(.removeAdsTapped)
            })
        }
        actions.append(AvailableAction("back", summary: "戻るボタンを押す（サマリーカードへ戻る）") { _ in
            summary.send(.analyticsDismissed)
        })
        return actions
    }

}
