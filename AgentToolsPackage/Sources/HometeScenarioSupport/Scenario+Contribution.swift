//
//  Scenario+Contribution.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

extension Scenario {

    /// 貢献度のサマリーカードを一番下の画面にする。iOSでカードが出たときと同じく、集計を始めた状態から始める
    @MainActor
    static func makeContributionRoot(
        isPremium: Bool,
        houseworkManager: HouseworkManager,
        calendar: Calendar,
        tasks: TaskTracker
    ) -> AgentSession.Root {
        let summary = ContributionSummaryViewModel(
            context: .init(
                now: now,
                members: members,
                account: account,
                isPremium: isPremium,
                isAdsEnabled: true
            ),
            contributionStore: ContributionStore(houseworkManager: houseworkManager, calendar: calendar),
            analyticsClient: .init(),
            intentDonationClient: .init(),
            calendar: calendar,
            tasks: tasks
        )
        summary.send(.contributionChanged)
        return .contribution(summary, calendar: calendar)
    }

}
