//
//  SettingView.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/11.
//

import HometeModel
import HometeUI
import SwiftUI

/// 設定画面
/// - Note: メニューの操作・ログアウト・退会などの処理は`SettingMenuScreen`が受け持つ
public struct SettingView<ProfileIconContent: View>: View {

    let userName: String
    /// 自分のプロフィール画像の保存先。未登録なら`nil`
    let profileImageStoragePath: String?
    let plan: SubscriptionPlan
    /// 自分以外のグループのメンバー
    let otherMembers: [CohabitantMember]
    let menuGroups: [SettingMenuGroup]
    /// 運営からの未読の返信がある問い合わせの数
    let unreadInquiryCount: Int
    let isAnonymous: Bool
    /// プロフィール画像の保存先から表示する画像。読み込みはロジックを持つ側（`SettingFeature`）が行う
    let profileIcon: (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent
    let onTapProfile: () -> Void
    let onTapMenuItem: (SettingMenuItem) -> Void
    let onTapAccountLink: () -> Void
    let onTapLogout: () -> Void
    let onTapAccountDeletion: () -> Void
    let onTapClose: () -> Void

    public init(
        userName: String,
        profileImageStoragePath: String?,
        plan: SubscriptionPlan,
        otherMembers: [CohabitantMember],
        menuGroups: [SettingMenuGroup],
        unreadInquiryCount: Int,
        isAnonymous: Bool,
        @ViewBuilder profileIcon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent,
        onTapProfile: @escaping () -> Void,
        onTapMenuItem: @escaping (SettingMenuItem) -> Void,
        onTapAccountLink: @escaping () -> Void,
        onTapLogout: @escaping () -> Void,
        onTapAccountDeletion: @escaping () -> Void,
        onTapClose: @escaping () -> Void
    ) {
        self.userName = userName
        self.profileImageStoragePath = profileImageStoragePath
        self.plan = plan
        self.otherMembers = otherMembers
        self.menuGroups = menuGroups
        self.unreadInquiryCount = unreadInquiryCount
        self.isAnonymous = isAnonymous
        self.profileIcon = profileIcon
        self.onTapProfile = onTapProfile
        self.onTapMenuItem = onTapMenuItem
        self.onTapAccountLink = onTapAccountLink
        self.onTapLogout = onTapLogout
        self.onTapAccountDeletion = onTapAccountDeletion
        self.onTapClose = onTapClose
    }

    public var body: some View {
        // 表示項目が画面高さを超えるとナビゲーションバー領域にコンテンツが食い込むためScrollViewで包む
        ScrollView {
            VStack(spacing: .space32) {
                VStack(spacing: .space24) {
                    profileRow
                    planSection(plan: plan)
                    GroupMemberListView(members: otherMembers) { member in
                        profileIcon(member.profileImageStoragePath, Self.memberIconDiameter)
                    }
                    Spacer()
                        .frame(height: .space16)
                    ForEach(menuGroups) { group in
                        SettingMenuSectionContent(
                            group: group,
                            plan: plan,
                            badgeCount: badgeCount(for:),
                            onTap: onTapMenuItem
                        )
                    }
                }
                VStack(spacing: .space24) {
                    // 匿名のアカウントはログアウトすると二度と入れなくなるため、代わりにApple連携を出す
                    if isAnonymous {
                        VStack(spacing: .space8) {
                            Button {
                                onTapAccountLink()
                            } label: {
                                Text("Appleでサインイン", bundle: #bundle)
                                    .frame(maxWidth: .infinity)
                            }
                            .primaryButtonStyle()
                            Text("家事の記録を始めるには、Appleでのサインインが必要です", bundle: #bundle)
                                .font(with: .caption)
                                .foregroundStyle(.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                    } else {
                        Button {
                            onTapLogout()
                        } label: {
                            Text("ログアウト", bundle: #bundle)
                                .frame(maxWidth: .infinity)
                        }
                        .subPrimaryButtonStyle()
                    }
                    Button {
                        onTapAccountDeletion()
                    } label: {
                        Text("退会", bundle: #bundle)
                            .frame(maxWidth: .infinity)
                    }
                    .destructiveButtonStyle()
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, .space16)
            .padding(.vertical, .space16)
        }
        .navigationTitle(.localized("設定"))
        // ホーム・家事ボード・分析のタブとそろえて、画面の地はミルク色にする
        .background(.backgroundScreen)
        .inlineNavigationBarTitleDisplayMode()
        .softTopScrollEdgeEffect()
        .trailingToolbarItem {
            leadingNavigationBarContent()
        }
    }

}

// MARK: - 表示内容

private extension SettingView {

    /// 自分のプロフィール画像の直径
    static var ownIconDiameter: CGFloat {
        56
    }

    /// メンバーの一覧に出すプロフィール画像の直径
    static var memberIconDiameter: CGFloat {
        40
    }

    func badgeCount(for item: SettingMenuItem) -> Int {
        item == .inquiry ? unreadInquiryCount : 0
    }

}

private extension SettingView {

    func leadingNavigationBarContent() -> some View {
        NavigationBarButton(label: .close) {
            onTapClose()
        }
    }

    /// 自分のプロフィール画像とユーザー名。押すとプロフィール設定の画面を開く
    var profileRow: some View {
        Button {
            onTapProfile()
        } label: {
            HStack(spacing: .space16) {
                profileIcon(profileImageStoragePath, Self.ownIconDiameter)
                VStack(alignment: .leading, spacing: .space4) {
                    Text(userName)
                        .font(with: .headLineS)
                        .lineLimit(1)
                    Text("プロフィールを編集", bundle: #bundle)
                        .font(with: .caption)
                        .foregroundStyle(.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.textSecondary)
            }
            .foregroundStyle(.textPrimary)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    func planSection(plan: SubscriptionPlan) -> some View {
        VStack(spacing: .space8) {
            HStack(spacing: .zero) {
                Text("ご利用中のプラン:", bundle: #bundle)
                    .font(with: .headLineS)
                Spacer()
                VStack(alignment: .trailing, spacing: .space4) {
                    switch plan {
                    case .free:
                        Text("無料プラン", bundle: #bundle)
                            .font(with: .body)

                    case let .subscription(period, nextRenewalDate, willRenew):
                        Text(period.displayName)
                            .font(with: .body)
                            .lineLimit(1)
                        if let nextRenewalDate {
                            expirationText(date: nextRenewalDate, willRenew: willRenew)
                                .font(with: .caption)
                        }
                    }
                }
            }
        }
    }

    /// 解約済みの場合は更新されないため、日付の意味づけを切り替える
    @ViewBuilder
    func expirationText(date: Date, willRenew: Bool) -> some View {
        let formattedDate = date.formatted(date: .abbreviated, time: .omitted)

        if willRenew {
            Text("次回更新日: \(formattedDate)", bundle: #bundle)
        } else {
            Text("有効期限: \(formattedDate)", bundle: #bundle)
        }
    }

}

#if DEBUG
#Preview("SettingView_グループ未登録") {
    SettingView(
        userName: "Hoge",
        profileImageStoragePath: nil,
        plan: .free,
        otherMembers: [],
        menuGroups: SettingMenuGroup.make(from: SettingMenuItem.displayItems(
            isRegisteredGroup: false,
            isAvailableInvitationLink: true
        )),
        unreadInquiryCount: 0,
        isAnonymous: false,
        profileIcon: { _, diameter in ProfileIcon(image: nil, diameter: diameter) },
        onTapProfile: {},
        onTapMenuItem: { _ in },
        onTapAccountLink: {},
        onTapLogout: {},
        onTapAccountDeletion: {},
        onTapClose: {}
    )
}

#Preview("SettingView_匿名") {
    SettingView(
        userName: "Hoge",
        profileImageStoragePath: nil,
        plan: .free,
        otherMembers: [],
        menuGroups: SettingMenuGroup.make(from: SettingMenuItem.displayItems(
            isRegisteredGroup: false,
            isAvailableInvitationLink: true
        )),
        unreadInquiryCount: 0,
        isAnonymous: true,
        profileIcon: { _, diameter in ProfileIcon(image: nil, diameter: diameter) },
        onTapProfile: {},
        onTapMenuItem: { _ in },
        onTapAccountLink: {},
        onTapLogout: {},
        onTapAccountDeletion: {},
        onTapClose: {}
    )
}

#Preview("SettingView_グループ登録済み") {
    SettingView(
        userName: "Hoge",
        profileImageStoragePath: nil,
        plan: .free,
        otherMembers: [
            .init(id: "user1", userName: "山田太郎"),
            .init(id: "user2", userName: "佐藤花子"),
        ],
        menuGroups: SettingMenuGroup.make(from: SettingMenuItem.displayItems(
            isRegisteredGroup: true,
            isAvailableInvitationLink: true
        )),
        unreadInquiryCount: 0,
        isAnonymous: false,
        profileIcon: { _, diameter in ProfileIcon(image: nil, diameter: diameter) },
        onTapProfile: {},
        onTapMenuItem: { _ in },
        onTapAccountLink: {},
        onTapLogout: {},
        onTapAccountDeletion: {},
        onTapClose: {}
    )
}

#Preview("SettingView_プレミアム登録済み") {
    SettingView(
        userName: "Hoge",
        profileImageStoragePath: nil,
        plan: .subscription(
            period: .monthly,
            // VRTで日付表示がブレないよう固定値にする（TZ差で日付がずれないよう正午JST）
            nextRenewalDate: .previewDate(year: 2026, month: 6, day: 17, hour: 12),
            willRenew: true
        ),
        otherMembers: [
            .init(id: "user1", userName: "山田太郎"),
            .init(id: "user2", userName: "佐藤花子"),
        ],
        menuGroups: SettingMenuGroup.make(from: SettingMenuItem.displayItems(
            isRegisteredGroup: true,
            isAvailableInvitationLink: true
        )),
        unreadInquiryCount: 0,
        isAnonymous: false,
        profileIcon: { _, diameter in ProfileIcon(image: nil, diameter: diameter) },
        onTapProfile: {},
        onTapMenuItem: { _ in },
        onTapAccountLink: {},
        onTapLogout: {},
        onTapAccountDeletion: {},
        onTapClose: {}
    )
}

#Preview("SettingView_プレミアム登録済み_解約済み") {
    SettingView(
        userName: "Hoge",
        profileImageStoragePath: nil,
        plan: .subscription(
            period: .yearly,
            // VRTで日付表示がブレないよう固定値にする（TZ差で日付がずれないよう正午JST）
            nextRenewalDate: .previewDate(year: 2026, month: 5, day: 28, hour: 12),
            willRenew: false
        ),
        otherMembers: [
            .init(id: "user1", userName: "山田太郎"),
            .init(id: "user2", userName: "佐藤花子"),
        ],
        menuGroups: SettingMenuGroup.make(from: SettingMenuItem.displayItems(
            isRegisteredGroup: true,
            isAvailableInvitationLink: true
        )),
        unreadInquiryCount: 0,
        isAnonymous: false,
        profileIcon: { _, diameter in ProfileIcon(image: nil, diameter: diameter) },
        onTapProfile: {},
        onTapMenuItem: { _ in },
        onTapAccountLink: {},
        onTapLogout: {},
        onTapAccountDeletion: {},
        onTapClose: {}
    )
}

#Preview("SettingView_プロフィール画像登録済み") {
    SettingView(
        userName: "Hoge",
        profileImageStoragePath: "Account/own/ProfileImages/a.jpg",
        plan: .free,
        otherMembers: [
            .init(id: "user1", userName: "山田太郎", profileImageStoragePath: "Account/user1/ProfileImages/b.jpg"),
            .init(id: "user2", userName: "佐藤花子"),
        ],
        menuGroups: SettingMenuGroup.make(from: SettingMenuItem.displayItems(
            isRegisteredGroup: true,
            isAvailableInvitationLink: true
        )),
        unreadInquiryCount: 0,
        isAnonymous: false,
        profileIcon: { storagePath, diameter in
            ProfileIcon(image: storagePath.map { _ in .makeForPreview(width: 160, height: 160) }, diameter: diameter)
        },
        onTapProfile: {},
        onTapMenuItem: { _ in },
        onTapAccountLink: {},
        onTapLogout: {},
        onTapAccountDeletion: {},
        onTapClose: {}
    )
}
#endif
