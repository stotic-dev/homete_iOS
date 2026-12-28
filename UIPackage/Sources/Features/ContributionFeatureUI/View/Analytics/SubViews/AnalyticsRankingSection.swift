//
//  AnalyticsRankingSection.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/05/08.
//

import HometeModel
import HometeUI
import SwiftUI

public struct AnalyticsRankingSection<ProfileIconContent: View>: View {

    let pointRanking: [ContributionAnalyticsRankItem]
    let achievementRanking: [ContributionAnalyticsRankItem]
    let selectedPriodType: DisplayPointPeriod.PeriodType
    /// プロフィール画像の保存先を引くためのメンバー一覧
    let members: CohabitantMemberList
    /// メンバーのプロフィール画像。保存先から読み込むため、ロジックを持つ側（`ContributionFeature`）が渡す
    let profileIcon: (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent

    @State private var selectedCriterion: ContributionAnalyticsRankingCriterion = .point

    /// ランキング行の高さ。プロフィール画像（40pt）と上下の余白が収まる高さ
    private static var rowHeight: CGFloat {
        72
    }

    public init(
        pointRanking: [ContributionAnalyticsRankItem],
        achievementRanking: [ContributionAnalyticsRankItem],
        selectedPriodType: DisplayPointPeriod.PeriodType,
        members: CohabitantMemberList,
        @ViewBuilder profileIcon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent,
        selectedCriterion: ContributionAnalyticsRankingCriterion = .point
    ) {
        self.pointRanking = pointRanking
        self.achievementRanking = achievementRanking
        self.selectedPriodType = selectedPriodType
        self.members = members
        self.profileIcon = profileIcon
        _selectedCriterion = State(initialValue: selectedCriterion)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: .space8) {
            Text("メンバー別ランキング", bundle: #bundle)
                .font(with: .headLineS)
                .foregroundStyle(.textPrimary)

            Picker(.localized("ランキング種別"), selection: $selectedCriterion) {
                ForEach(ContributionAnalyticsRankingCriterion.allCases) { criterion in
                    Text(criterion.title).tag(criterion)
                }
            }
            .pickerStyle(.segmented)

            #if os(iOS)
            TabView(selection: $selectedCriterion) {
                rankingList(items: pointRanking, criterion: .point)
                    .tag(ContributionAnalyticsRankingCriterion.point)

                rankingList(items: achievementRanking, criterion: .achievement)
                    .tag(ContributionAnalyticsRankingCriterion.achievement)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: tabViewHeight)
            #endif
        }
    }

}

private extension AnalyticsRankingSection {

    func rankingList(
        items: [ContributionAnalyticsRankItem],
        criterion: ContributionAnalyticsRankingCriterion
    ) -> some View {
        VStack(spacing: .zero) {
            ForEach(items) { item in
                AnalyticsRankingRow(
                    item: item,
                    criterion: criterion,
                    averageDenominator: averageDenominator,
                    profileImageStoragePath: members.member(item.userId)?.profileImageStoragePath,
                    profileIcon: profileIcon
                )
                .padding(.vertical, .space16)
                .frame(height: Self.rowHeight)
                // カードの下端と線が重ならないよう、区切り線は行の間にだけ引く
                if item.id != items.last?.id {
                    Divider()
                }
            }
        }
    }

    var tabViewHeight: CGFloat {
        let rowCount = max(pointRanking.count, achievementRanking.count, 1)
        return CGFloat(rowCount) * (Self.rowHeight + 1)
    }

    var averageDenominator: AnalyticsRankingRow<ProfileIconContent>.AverageDenominator {
        switch selectedPriodType {
        case .week, .month: .day
        case .year: .month
        }
    }

}

#if DEBUG
#Preview("AnalyticsRankingSection_週", traits: .sizeThatFitsLayout) {
    AnalyticsRankingSection(
        pointRanking: [
            .init(rank: 1, userId: "user1", userName: "田中", isMe: true, totalValue: 78, averageValue: 11.1),
            .init(rank: 2, userId: "user2", userName: "佐藤", isMe: false, totalValue: 60, averageValue: 8.6),
            .init(rank: 3, userId: "user3", userName: "佐藤", isMe: false, totalValue: 50, averageValue: 8.2),
            .init(rank: 4, userId: "user4", userName: "佐藤", isMe: false, totalValue: 40, averageValue: 8.1),
        ],
        achievementRanking: [
            .init(rank: 1, userId: "user1", userName: "田中", isMe: true, totalValue: 5, averageValue: 0.7),
            .init(rank: 2, userId: "user2", userName: "佐藤", isMe: false, totalValue: 3, averageValue: 0.4),
            .init(rank: 3, userId: "user3", userName: "佐藤", isMe: false, totalValue: 50, averageValue: 8.2),
            .init(rank: 4, userId: "user4", userName: "佐藤", isMe: false, totalValue: 40, averageValue: 8.1),
        ],
        selectedPriodType: .week,
        members: .init(
            value: [.init(id: "user1", userName: "田中", profileImageStoragePath: "Account/user1/ProfileImages/a.jpg")],
            ownId: "user1"
        ),
        profileIcon: ProfileIcon.preview
    )
    .setupEnvironmentForPreview()
}

#Preview("AnalyticsRankingSection_年", traits: .sizeThatFitsLayout) {
    AnalyticsRankingSection(
        pointRanking: [
            .init(rank: 1, userId: "user2", userName: "佐藤", isMe: false, totalValue: 350, averageValue: 29.2),
            .init(rank: 2, userId: "user1", userName: "田中", isMe: true, totalValue: 280, averageValue: 23.3),
        ],
        achievementRanking: [
            .init(rank: 1, userId: "user1", userName: "田中", isMe: true, totalValue: 24, averageValue: 2.0),
            .init(rank: 2, userId: "user2", userName: "佐藤", isMe: false, totalValue: 18, averageValue: 1.5),
        ],
        selectedPriodType: .year,
        members: .init(
            value: [.init(id: "user1", userName: "田中", profileImageStoragePath: "Account/user1/ProfileImages/a.jpg")],
            ownId: "user1"
        ),
        profileIcon: ProfileIcon.preview
    )
    .setupEnvironmentForPreview()
}
#endif
