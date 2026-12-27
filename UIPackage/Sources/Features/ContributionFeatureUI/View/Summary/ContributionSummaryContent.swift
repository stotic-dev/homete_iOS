//
//  ContributionSummaryContent.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/04/25.
//

import HometeModel
import HometeUI
import SwiftUI
#if canImport(Prefire)
import Prefire
#endif

public struct ContributionSummaryContent<ProfileIconContent: View>: View {

    @Environment(\.calendar) var calendar
    @Environment(\.locale) var locale
    @Environment(\.now) var now

    let summaries: AllUserPointSummary
    let onTapShowAnalytics: () -> Void
    /// メンバーのプロフィール画像。保存先から読み込むため、ロジックを持つ側（`ContributionFeature`）が渡す
    let profileIcon: (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent

    public init(
        summaries: AllUserPointSummary,
        onTapShowAnalytics: @escaping () -> Void,
        @ViewBuilder profileIcon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent
    ) {
        self.summaries = summaries
        self.onTapShowAnalytics = onTapShowAnalytics
        self.profileIcon = profileIcon
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: .space24) {
            Text(monthTitle)
                .font(with: .headLineM)
                .foregroundStyle(.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if summaries.hasData {
                MemberShareSummary(
                    items: summaries.items.map { item in
                        .init(
                            id: item.userId,
                            name: item.userName,
                            value: item.monthlyPoint.value,
                            detail: .localized(
                                "\(item.achievedCount)件・\(item.monthlyPoint.value)pt",
                                comment: "メンバーが今月終えた家事の件数と、もらったポイント"
                            ),
                            profileImageStoragePath: item.profileImageStoragePath
                        )
                    },
                    profileIcon: profileIcon
                )
                showAnalyticsButton
            } else {
                emptyContent
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

}

// MARK: - UI定義

private extension ContributionSummaryContent {

    var showAnalyticsButton: some View {
        Button(.localized("もっと詳しく見る")) {
            onTapShowAnalytics()
        }
        .subPrimaryButtonStyle()
        .frame(maxWidth: .infinity)
    }

    var emptyContent: some View {
        VStack(spacing: .space8) {
            HometteView(.cheer)
            Text("今月の記録はまだありません。家事をひとつ終えると、ここに表示されます", bundle: #bundle)
                .font(with: .headLineS)
                .foregroundStyle(.textPrimary)
                .multilineTextAlignment(.center)
            Text("これまでの貢献履歴なら振り返れます", bundle: #bundle)
                .font(with: .body)
                .foregroundStyle(.textSecondary)
                .multilineTextAlignment(.center)
            Spacer()
                .frame(height: .space16)
            showAnalyticsButton
        }
        .frame(maxWidth: .infinity)
    }

    var monthTitle: LocalizedStringResource {
        // 月の表し方（10月 / October）は言語で変わるため、数字ではなく月の名前を差し込む
        let month = now.formatted(
            Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).month(.wide)
        )
        return .localized("\(month)のがんばり", comment: "月の名前が入る（例: 10月のがんばり）")
    }

}

#if DEBUG
#Preview("ContributionSummaryContent_データ有り", traits: .sizeThatFitsLayout) {
    ContributionSummaryContent(
        summaries: AllUserPointSummary(items: [
            UserPointSummary(
                userId: "user1",
                userName: "田中",
                isMe: true,
                monthlyPoint: .init(value: 120),
                achievedCount: 5,
                profileImageStoragePath: "Account/user1/ProfileImages/a.jpg"
            ),
            UserPointSummary(
                userId: "user2",
                userName: "佐藤",
                isMe: false,
                monthlyPoint: .init(value: 40),
                achievedCount: 2
            ),
        ]),
        onTapShowAnalytics: {},
        profileIcon: ProfileIcon.preview
    )
    .environment(\.now, .previewDate(year: 2026, month: 4, day: 1))
    .setupEnvironmentForPreview()
    #if canImport(Prefire)
        .snapshot(perceptualPrecision: 0.95)
    #endif
}

#Preview("ContributionSummaryContent_データ無し", traits: .sizeThatFitsLayout) {
    ContributionSummaryContent(
        summaries: AllUserPointSummary(items: []),
        onTapShowAnalytics: {},
        profileIcon: ProfileIcon.preview
    )
    .environment(\.now, .previewDate(year: 2026, month: 4, day: 1))
    .setupEnvironmentForPreview()
}
#endif
