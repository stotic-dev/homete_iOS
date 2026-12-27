//
//  HouseworkRequestView.swift
//  LocalPackage
//

import HometeModel
import HometeResources
import HometeUI
import SwiftUI

/// 家事をお願いする人を選ぶハーフモーダルの中身（ADR-0087）
/// - Note: お願いは`HouseworkRequestSheet`が受け持つ。`NavigationStack`の中に置かれる前提でツールバーの項目を並べる
public struct HouseworkRequestView<ProfileIconContent: View>: View {

    /// お願いする人として選べるメンバー
    let selectableMembers: [CohabitantMember]
    /// 選んでいるメンバーのユーザーID
    let selectedMemberId: String?
    /// お願いする家事の件数。2件以上ならまとめてお願いする
    let itemCount: Int
    /// お願いし直すか（お願いする家事が、どれもお願い中）
    let isReassigning: Bool
    let canRequest: Bool
    /// プロフィール画像の保存先から表示する画像。読み込みはロジックを持つ側（`HouseworkFeature`）が行う
    let profileIcon: (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent
    let onSelectMember: (String) -> Void
    let onTapClose: () -> Void
    let onTapRequest: () -> Void

    public init(
        selectableMembers: [CohabitantMember],
        selectedMemberId: String?,
        itemCount: Int,
        isReassigning: Bool,
        canRequest: Bool,
        @ViewBuilder profileIcon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent,
        onSelectMember: @escaping (String) -> Void,
        onTapClose: @escaping () -> Void,
        onTapRequest: @escaping () -> Void
    ) {
        self.selectableMembers = selectableMembers
        self.selectedMemberId = selectedMemberId
        self.itemCount = itemCount
        self.isReassigning = isReassigning
        self.canRequest = canRequest
        self.profileIcon = profileIcon
        self.onSelectMember = onSelectMember
        self.onTapClose = onTapClose
        self.onTapRequest = onTapRequest
    }

    public var body: some View {
        ContentFittingSheetScrollView {
            VStack(alignment: .leading, spacing: .space16) {
                Text(caption)
                    .font(with: .caption)
                    .foregroundStyle(.textSecondary)
                SectionCard(.localized("お願いする人")) {
                    ForEach(Array(selectableMembers.enumerated()), id: \.element.id) { index, member in
                        if index > 0 {
                            Divider()
                        }
                        memberRow(member)
                    }
                }
            }
            .padding(.horizontal, .space16)
            .padding(.vertical, .space24)
        }
        .navigationTitle(title)
        .inlineNavigationBarTitleDisplayMode()
        .leadingToolbarItem {
            NavigationBarButton(label: .close) {
                onTapClose()
            }
        }
        .trailingToolbarItem {
            NavigationBarPrimaryActionButton(systemImage: "paperplane.fill") {
                onTapRequest()
            }
            .foregroundStyle(.textOnAccent)
            .disabled(!canRequest)
        }
    }

}

// MARK: - UI定義

private extension HouseworkRequestView {

    var title: LocalizedStringResource {
        isReassigning ? .localized("ほかの人にお願いする") : .localized("お願いする")
    }

    var caption: LocalizedStringResource {
        itemCount > 1
            ? .localized("選んだ\(itemCount)件の家事を、同じ人にお願いします。お願いされた人に通知が届きます。")
            : .localized("お願いされた人に通知が届きます。お願いされた人も、ほかの人へお願いし直せます。")
    }

    func memberRow(_ member: CohabitantMember) -> some View {
        Button {
            onSelectMember(member.id)
        } label: {
            HStack(spacing: .space8) {
                profileIcon(member.profileImageStoragePath, Self.iconDiameter)
                    .accessibilityHidden(true)
                Text(member.userName)
                    .font(with: .body)
                    .foregroundStyle(.textPrimary)
                Spacer(minLength: .zero)
                Image(systemName: member.id == selectedMemberId ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(member.id == selectedMemberId ? .fillAccent : .textSecondary)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(member.id == selectedMemberId ? .isSelected : [])
    }

    /// プロフィール画像の直径。名前の文字（`body`）と並べて浮かない大きさ
    static var iconDiameter: CGFloat {
        28
    }

}

#if DEBUG
#Preview("HouseworkRequestView_1人を選んだ") {
    NavigationStack {
        HouseworkRequestView(
            selectableMembers: [.init(id: "partner", userName: "はなこ"), .init(id: "child", userName: "じろう")],
            selectedMemberId: "partner",
            itemCount: 1,
            isReassigning: false,
            canRequest: true,
            profileIcon: ProfileIcon.preview,
            onSelectMember: { _ in },
            onTapClose: {},
            onTapRequest: {}
        )
    }
}

#Preview("HouseworkRequestView_お願いし直す") {
    NavigationStack {
        HouseworkRequestView(
            selectableMembers: [.init(id: "child", userName: "じろう")],
            selectedMemberId: nil,
            itemCount: 1,
            isReassigning: true,
            canRequest: false,
            profileIcon: ProfileIcon.preview,
            onSelectMember: { _ in },
            onTapClose: {},
            onTapRequest: {}
        )
    }
}

#Preview("HouseworkRequestView_まとめてお願いする") {
    NavigationStack {
        HouseworkRequestView(
            selectableMembers: [.init(id: "partner", userName: "はなこ"), .init(id: "child", userName: "じろう")],
            selectedMemberId: nil,
            itemCount: 3,
            isReassigning: false,
            canRequest: false,
            profileIcon: ProfileIcon.preview,
            onSelectMember: { _ in },
            onTapClose: {},
            onTapRequest: {}
        )
    }
}
#endif
