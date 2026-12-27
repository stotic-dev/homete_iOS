//
//  HouseworkDetailItemListContent.swift
//  homete
//
//  Created by 佐藤汰一 on 2026/01/04.
//

import HometeModel
import HometeResources
import HometeUI
import SwiftUI

public struct HouseworkDetailItemListContent<ProfileIconContent: View>: View {

    @Environment(\.calendar) var calendar

    let cohabitantMemberList: CohabitantMemberList
    /// プロフィール画像の保存先から表示する画像。読み込みはロジックを持つ側（`HouseworkFeature`）が行う
    let profileIcon: (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent
    let item: HouseworkBoardItem
    /// 家事に届いたありがとう。届いていなければ空
    var thanksMessages: [HouseworkThanksMessage] = []

    public init(
        cohabitantMemberList: CohabitantMemberList,
        @ViewBuilder profileIcon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent,
        item: HouseworkBoardItem,
        thanksMessages: [HouseworkThanksMessage] = []
    ) {
        self.cohabitantMemberList = cohabitantMemberList
        self.profileIcon = profileIcon
        self.item = item
        self.thanksMessages = thanksMessages
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: .space24) {
            SectionCard(.localized("家事の情報")) {
                HouseworkDetailItemRow(title: .localized("予定日")) {
                    valueText(item.formattedIndexedDate(calendar: calendar))
                }
                if let postponedFromDate = item.formattedPostponedFromDate(calendar: calendar) {
                    Divider()
                    HouseworkDetailItemRow(title: .localized("まわす前の日")) {
                        valueText(postponedFromDate)
                    }
                }
                Divider()
                HouseworkDetailItemRow(title: .localized("ステータス")) {
                    Text(item.state.segmentTitle)
                        .font(with: .body)
                        .foregroundStyle(.textSecondary)
                }
                Divider()
                HouseworkDetailItemRow(title: .localized("ポイント")) {
                    PointLabel(point: item.earnedPoint)
                }
                if let effortLabel {
                    Divider()
                    HouseworkDetailItemRow(title: .localized("がんばり")) {
                        valueText(effortLabel)
                    }
                }
            }
            if let requestee {
                SectionCard(.localized("お願い")) {
                    requestRow(requestee: requestee)
                }
            }
            if !executors.isEmpty {
                SectionCard(.localized("担当者")) {
                    ForEach(Array(executors.enumerated()), id: \.element.executor.userId) { index, executor in
                        if index > 0 {
                            Divider()
                        }
                        executorRow(executor.executor, member: executor.member)
                    }
                }
            }
            if !thanksMessages.isEmpty {
                SectionCard(.localized("ありがとう")) {
                    ForEach(thanksMessages.indices, id: \.self) { index in
                        if index > 0 {
                            Divider()
                        }
                        thanksMessageRow(thanksMessages[index])
                    }
                }
            }
        }
    }

}

private extension HouseworkDetailItemListContent {

    /// グループのメンバーの担当者（グループを抜けたメンバーは名前が分からないため出さない）
    var executors: [(executor: HouseworkExecutor, member: CohabitantMember)] {
        item.executors.compactMap { executor in
            cohabitantMemberList.member(executor.userId).map { (executor, $0) }
        }
    }

    /// お願いされた人（グループを抜けたメンバーは名前が分からないため出さない。ADR-0087）
    var requestee: CohabitantMember? {
        item.request.flatMap { cohabitantMemberList.member($0.requesteeId) }
    }

    /// お願いされた人と、お願いした人。未完了ならお願い中、済んだ後はお願いした家事として出す
    func requestRow(requestee: CohabitantMember) -> some View {
        HStack(spacing: .space8) {
            profileIcon(requestee.profileImageStoragePath, ProfileNameLabel<ProfileIconContent>.Size.medium.diameter)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: .space4) {
                Text(requestLabel(requestee: requestee))
                    .font(with: .body)
                    .foregroundStyle(.textPrimary)
                if let requesterName {
                    Text("\(requesterName)さんから", bundle: #bundle)
                        .font(with: .caption)
                        .foregroundStyle(.textSecondary)
                }
            }
            Spacer(minLength: .zero)
        }
        .accessibilityElement(children: .combine)
    }

    func requestLabel(requestee: CohabitantMember) -> LocalizedStringResource {
        let isOwn = requestee.id == cohabitantMemberList.ownId
        return switch (item.state == .incomplete, isOwn) {
        case (true, true):
            .localized("あなたにお願い中")
        case (true, false):
            .localized("\(requestee.userName)さんにお願い中", comment: "お願いされた人の名前")
        case (false, true):
            .localized("あなたにお願いした家事")
        case (false, false):
            .localized("\(requestee.userName)さんにお願いした家事", comment: "お願いされた人の名前")
        }
    }

    /// お願いした人の名前。自分がお願いした・グループを抜けたメンバーなら出さない
    var requesterName: String? {
        guard let requesterId = item.request?.requesterId, requesterId != cohabitantMemberList.ownId else {
            return nil
        }
        return cohabitantMemberList.userName(requesterId)
    }

    /// 完了した家事の頑張り度。上乗せしたときはポイントの内訳を添える（例: `がんばった（10pt → 12pt）`）
    var effortLabel: LocalizedStringResource? {
        guard item.state == .completed else { return nil }

        guard let pointBreakdown = item.effort.pointBreakdown(basePoint: item.originalItem.point) else {
            return item.effort.title
        }
        return .localized(
            "\(item.effort.title)（\(pointBreakdown)）",
            comment: "1つめはがんばり、2つめはポイントの内訳（例: がんばった（10pt → 12pt））"
        )
    }

    /// 複数人で担当した家事は、名前の横に割合とポイントを添える（例: `60%（6pt）`）
    func executorShareLabel(_ executor: HouseworkExecutor) -> String? {
        guard item.executors.count > 1 else { return nil }

        return "\(executor.percentage)%（\(executor.point)pt）"
    }

    func valueText(_ value: String) -> some View {
        valueText(Text(value))
    }

    func valueText(_ value: LocalizedStringResource) -> some View {
        valueText(Text(value))
    }

    func valueText(_ text: Text) -> some View {
        text
            .font(with: .body)
            .foregroundStyle(.textSecondary)
    }

    /// 担当者のプロフィール画像と名前。画像が未登録の人は既定のアイコンを出す
    func executorRow(_ executor: HouseworkExecutor, member: CohabitantMember) -> some View {
        HStack(spacing: .space16) {
            ProfileNameLabel(member: member, size: .medium, icon: profileIcon)
            Spacer(minLength: .zero)
            if let shareLabel = executorShareLabel(executor) {
                valueText(shareLabel)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// ありがとうを送った人のプロフィール画像の直径。「〜さんから」の文字（`boldCaption`）と並べて浮かない、
    /// `ProfileNameLabel`の`.small`と同じ大きさ
    static var thanksSenderIconDiameter: CGFloat {
        20
    }

    func thanksMessageRow(_ thanksMessage: HouseworkThanksMessage) -> some View {
        VStack(alignment: .leading, spacing: .space4) {
            // 「〜さんから」という文の中に名前があるので、ProfileNameLabelではなく画像だけを文の前に置く
            HStack(spacing: .space4) {
                Image(systemName: "heart.fill")
                    .foregroundStyle(.fillThanks)
                profileIcon(thanksMessage.sender.profileImageStoragePath, Self.thanksSenderIconDiameter)
                    .accessibilityHidden(true)
                Text("\(thanksMessage.sender.userName)さんから", bundle: #bundle)
                    .lineLimit(1)
            }
            .font(with: .boldCaption)
            .foregroundStyle(.textPrimary)
            // メッセージを書かずに伝えたありがとうは、ハートをタップしたときの気持ちを代わりに添える
            (thanksMessage.comment.map { Text(verbatim: $0) } ?? Text("ありがとう！", bundle: #bundle))
                .font(with: .body)
                .foregroundStyle(.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

}

#if DEBUG
#Preview("HouseworkDetailItemListContent_未完了時", traits: .sizeThatFitsLayout) {
    HouseworkDetailItemListContent(
        cohabitantMemberList: .init(value: [], ownId: ""),
        profileIcon: ProfileIcon.preview,
        item: .makeForPreview(
            title: "洗濯",
            point: 10
        )
    )
    .padding()
    .setupEnvironmentForPreview()
}

#Preview("HouseworkDetailItemListContent_お願い中", traits: .sizeThatFitsLayout) {
    HouseworkDetailItemListContent(
        cohabitantMemberList: .init(
            value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
            ownId: "own"
        ),
        profileIcon: ProfileIcon.preview,
        item: .makeForPreview(
            title: "ゴミ出し",
            point: 10,
            request: .init(requesteeId: "own", requesterId: "partner", requestedAt: .distantPast)
        )
    )
    .padding()
    .setupEnvironmentForPreview()
}

#Preview("HouseworkDetailItemListContent_同居人にお願い中", traits: .sizeThatFitsLayout) {
    HouseworkDetailItemListContent(
        cohabitantMemberList: .init(
            value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
            ownId: "own"
        ),
        profileIcon: ProfileIcon.preview,
        item: .makeForPreview(
            title: "ゴミ出し",
            point: 10,
            request: .init(requesteeId: "partner", requesterId: "own", requestedAt: .distantPast)
        )
    )
    .padding()
    .setupEnvironmentForPreview()
}

#Preview("HouseworkDetailItemListContent_お願いされた家事を済ませた", traits: .sizeThatFitsLayout) {
    HouseworkDetailItemListContent(
        cohabitantMemberList: .init(
            value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
            ownId: "own"
        ),
        profileIcon: ProfileIcon.preview,
        item: .makeForPreview(
            title: "ゴミ出し",
            point: 10,
            state: .completed,
            executorId: "own",
            executedAt: .distantPast,
            request: .init(requesteeId: "own", requesterId: "partner", requestedAt: .distantPast)
        )
    )
    .padding()
    .setupEnvironmentForPreview()
}

#Preview("HouseworkDetailItemListContent_お願いした家事が済んだ", traits: .sizeThatFitsLayout) {
    HouseworkDetailItemListContent(
        cohabitantMemberList: .init(
            value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
            ownId: "own"
        ),
        profileIcon: ProfileIcon.preview,
        item: .makeForPreview(
            title: "ゴミ出し",
            point: 10,
            state: .completed,
            executorId: "partner",
            executedAt: .distantPast,
            request: .init(requesteeId: "partner", requesterId: "own", requestedAt: .distantPast)
        )
    )
    .padding()
    .setupEnvironmentForPreview()
}

#Preview("HouseworkDetailItemListContent_まわした家事", traits: .sizeThatFitsLayout) {
    HouseworkDetailItemListContent(
        cohabitantMemberList: .init(value: [], ownId: ""),
        profileIcon: ProfileIcon.preview,
        item: .makeForPreview(
            title: "洗濯",
            point: 10,
            postponedFrom: .init(value: .previewDate(year: 2025, month: 12, day: 31))
        )
    )
    .padding()
    .setupEnvironmentForPreview()
}

#Preview("HouseworkDetailItemListContent_完了時", traits: .sizeThatFitsLayout) {
    HouseworkDetailItemListContent(
        cohabitantMemberList: .init(
            value: [.init(id: "test", userName: "hogehoge")],
            ownId: "test"
        ),
        profileIcon: ProfileIcon.preview,
        item: .makeForPreview(
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "test",
            executedAt: .distantPast
        )
    )
    .padding()
    .setupEnvironmentForPreview()
}

#Preview("HouseworkDetailItemListContent_複数人で担当", traits: .sizeThatFitsLayout) {
    HouseworkDetailItemListContent(
        cohabitantMemberList: .init(
            value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
            ownId: "own"
        ),
        profileIcon: ProfileIcon.preview,
        item: .makeForPreview(
            title: "洗濯",
            point: 10,
            state: .completed,
            executors: [
                .init(userId: "own", percentage: 60, point: 6),
                .init(userId: "partner", percentage: 40, point: 4),
            ],
            executedAt: .distantPast
        )
    )
    .padding()
    .setupEnvironmentForPreview()
}

#Preview("HouseworkDetailItemListContent_ありがとうあり", traits: .sizeThatFitsLayout) {
    HouseworkDetailItemListContent(
        cohabitantMemberList: .init(
            value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
            ownId: "own"
        ),
        profileIcon: ProfileIcon.preview,
        item: .makeForPreview(
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own",
            executedAt: .distantPast
        ),
        thanksMessages: [
            .init(
                sender: .init(
                    id: "partner",
                    userName: "はなこ",
                    profileImageStoragePath: "Account/partner/ProfileImages/a.jpg"
                ),
                comment: "いつも洗濯してくれてありがとう！助かっています。"
            ),
            .init(sender: .init(id: "child", userName: "じろう"), comment: nil),
        ]
    )
    .padding()
    .setupEnvironmentForPreview()
}

#Preview("HouseworkDetailItemListContent_がんばった", traits: .sizeThatFitsLayout) {
    HouseworkDetailItemListContent(
        cohabitantMemberList: .init(
            value: [.init(id: "test", userName: "hogehoge")],
            ownId: "test"
        ),
        profileIcon: ProfileIcon.preview,
        item: .makeForPreview(
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "test",
            effort: .hard,
            executedAt: .distantPast
        )
    )
    .padding()
    .setupEnvironmentForPreview()
}

#Preview("HouseworkDetailItemListContent_プロフィール画像あり", traits: .sizeThatFitsLayout) {
    HouseworkDetailItemListContent(
        cohabitantMemberList: .init(
            value: [.init(id: "own", userName: "たいち", profileImageStoragePath: "Account/own/ProfileImages/a.jpg")],
            ownId: "own"
        ),
        profileIcon: ProfileIcon.preview,
        item: .makeForPreview(
            title: "洗濯",
            point: 10,
            state: .completed,
            executorId: "own",
            executedAt: .distantPast
        )
    )
    .padding()
    .setupEnvironmentForPreview()
}

// 画像を登録している人としていない人で担当した家事は、登録していない人だけ既定のアイコンになる
#Preview("HouseworkDetailItemListContent_複数人で担当_プロフィール画像あり", traits: .sizeThatFitsLayout) {
    HouseworkDetailItemListContent(
        cohabitantMemberList: .init(
            value: [
                .init(id: "own", userName: "たいち", profileImageStoragePath: "Account/own/ProfileImages/a.jpg"),
                .init(id: "partner", userName: "はなこ"),
            ],
            ownId: "own"
        ),
        profileIcon: ProfileIcon.preview,
        item: .makeForPreview(
            title: "洗濯",
            point: 10,
            state: .completed,
            executors: [
                .init(userId: "own", percentage: 60, point: 6),
                .init(userId: "partner", percentage: 40, point: 4),
            ],
            executedAt: .distantPast
        )
    )
    .padding()
    .setupEnvironmentForPreview()
}
#endif
